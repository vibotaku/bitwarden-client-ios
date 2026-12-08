import BitwardenKit
import CoreBluetooth
import Foundation
import OSLog

// MARK: - DongleBLEEvent

/// The CoreBluetooth callbacks a `DongleBLESession` waits for.
///
enum DongleBLEEvent {
    case stateUpdated(CBManagerState)
    case discovered(CBPeripheral)
    case connected
    case failedToConnect
    case disconnected
    case servicesDiscovered(success: Bool)
    case characteristicsDiscovered(success: Bool)
    case notificationStateUpdated(success: Bool)
    case wrote(success: Bool)
    case statusNotification(Data?)
}

// MARK: - DongleBLESession

/// One send to a dongle, from powering on Bluetooth to disconnecting.
///
/// All CoreBluetooth callbacks arrive on the session's private serial queue. They're turned into
/// events that the async `send(message:)` method waits for one at a time, each with a timeout.
///
final class DongleBLESession: NSObject, @unchecked Sendable {
    // MARK: Properties

    /// The name the dongle advertises.
    private let advertisedName: String

    /// The serial queue that all CoreBluetooth calls and callbacks run on.
    private let queue = DispatchQueue(label: "com.bitwarden.dongle-ble")

    /// The central manager. Creating it prompts for the Bluetooth permission the first time.
    private var central: CBCentralManager?

    /// The connected dongle.
    private var peripheral: CBPeripheral?

    /// Events that arrived while nothing was waiting.
    private var pendingEvents: [DongleBLEEvent] = []

    /// Whether Bluetooth has powered on during this session. Only used from `send(message:)`.
    private var hasPoweredOn = false

    /// The caller waiting for the next event, if any.
    private var waiter: (id: UUID, continuation: CheckedContinuation<DongleBLEEvent?, Never>)?

    // MARK: Initialization

    init(advertisedName: String) {
        self.advertisedName = advertisedName
        super.init()
    }

    // MARK: Methods

    /// Runs the send.
    ///
    func send(message: Data) async throws -> DongleStatus {
        try await powerOn()
        let peripheral = try await scan()
        try await connect(peripheral)
        let (rxCharacteristic, statusCharacteristic) = try await discoverCharacteristics(peripheral)
        try await subscribe(peripheral, to: statusCharacteristic)

        let maxChunkSize = queue.sync {
            min(
                max(
                    peripheral.maximumWriteValueLength(for: .withoutResponse),
                    DongleProtocol.defaultMTU - DongleProtocol.attWriteOverhead,
                ),
                DongleProtocol.maxMTU - DongleProtocol.attWriteOverhead,
            )
        }
        let chunks = DongleMessageCodec.frame(message: message, maxChunkSize: maxChunkSize)
        Logger.application.debug("Dongle write started (\(chunks.count) chunks)")
        for chunk in chunks {
            queue.sync { peripheral.writeValue(chunk, for: rxCharacteristic, type: .withResponse) }
            guard case let .wrote(success) = try await nextEvent(
                timeout: DongleProtocol.connectTimeout,
                matching: { if case .wrote = $0 { true } else { false } },
            ), success else {
                throw DongleSendError.connectionFailed
            }
        }
        Logger.application.debug("Dongle write finished, waiting for status")

        // `nextEvent` throws with the status when a status notification arrives.
        _ = try await nextEvent(timeout: DongleProtocol.statusTimeout) { _ in false }
        throw DongleSendError.timeout
    }

    /// Stops scanning, disconnects and releases the central manager.
    ///
    func close() {
        queue.sync {
            if let central {
                if central.isScanning { central.stopScan() }
                if let peripheral {
                    central.cancelPeripheralConnection(peripheral)
                    Logger.application.debug("Dongle disconnected")
                }
                central.delegate = nil
            }
            peripheral?.delegate = nil
            peripheral = nil
            central = nil
            pendingEvents = []
            if let waiter {
                self.waiter = nil
                waiter.continuation.resume(returning: nil)
            }
        }
    }

    // MARK: Private

    private func powerOn() async throws {
        queue.sync {
            central = CBCentralManager(
                delegate: self,
                queue: queue,
                options: [CBCentralManagerOptionShowPowerAlertKey: true],
            )
        }
        while true {
            let event: DongleBLEEvent
            do {
                event = try await nextEvent(
                    timeout: DongleProtocol.bluetoothReadyTimeout,
                    matching: { if case .stateUpdated = $0 { true } else { false } },
                )
            } catch DongleSendError.timeout {
                throw DongleSendError.bluetoothUnavailable
            }
            guard case let .stateUpdated(state) = event else { continue }
            switch state {
            case .poweredOn:
                hasPoweredOn = true
                return
            case .poweredOff:
                throw DongleSendError.bluetoothDisabled
            case .unauthorized:
                throw DongleSendError.bluetoothPermissionDenied
            case .unsupported:
                throw DongleSendError.bluetoothUnavailable
            case .resetting, .unknown:
                continue
            @unknown default:
                continue
            }
        }
    }

    private func scan() async throws -> CBPeripheral {
        Logger.application.debug("Dongle scan started")
        queue.sync {
            // Duplicates are allowed so the discovery that carries the scan response (the name)
            // is reported even if the advertising packet was reported first.
            central?.scanForPeripherals(
                withServices: [DongleProtocol.serviceUUID],
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true],
            )
        }
        defer {
            queue.sync { if central?.isScanning == true { central?.stopScan() } }
            Logger.application.debug("Dongle scan stopped")
        }
        let event: DongleBLEEvent
        do {
            event = try await nextEvent(
                timeout: DongleProtocol.scanTimeout,
                matching: { if case .discovered = $0 { true } else { false } },
            )
        } catch DongleSendError.timeout {
            throw DongleSendError.dongleNotFound
        }
        guard case let .discovered(peripheral) = event else {
            throw DongleSendError.dongleNotFound
        }
        return peripheral
    }

    private func connect(_ peripheral: CBPeripheral) async throws {
        Logger.application.debug("Dongle connecting")
        queue.sync {
            self.peripheral = peripheral
            peripheral.delegate = self
            central?.connect(peripheral)
        }
        let event = try await nextEvent(timeout: DongleProtocol.connectTimeout) { event in
            switch event {
            case .connected, .failedToConnect: true
            default: false
            }
        }
        guard case .connected = event else { throw DongleSendError.connectionFailed }
        Logger.application.debug("Dongle connected")
    }

    private func discoverCharacteristics(
        _ peripheral: CBPeripheral,
    ) async throws -> (rxCharacteristic: CBCharacteristic, statusCharacteristic: CBCharacteristic) {
        queue.sync { peripheral.discoverServices([DongleProtocol.serviceUUID]) }
        guard case let .servicesDiscovered(success) = try await nextEvent(
            timeout: DongleProtocol.connectTimeout,
            matching: { if case .servicesDiscovered = $0 { true } else { false } },
        ), success, let service = queue.sync(execute: {
            peripheral.services?.first { $0.uuid == DongleProtocol.serviceUUID }
        }) else {
            throw DongleSendError.connectionFailed
        }

        queue.sync {
            peripheral.discoverCharacteristics(
                [DongleProtocol.rxCharacteristicUUID, DongleProtocol.statusCharacteristicUUID],
                for: service,
            )
        }
        guard case let .characteristicsDiscovered(success) = try await nextEvent(
            timeout: DongleProtocol.connectTimeout,
            matching: { if case .characteristicsDiscovered = $0 { true } else { false } },
        ), success else {
            throw DongleSendError.connectionFailed
        }
        let characteristics = queue.sync { service.characteristics ?? [] }
        let rxCharacteristic = characteristics.first { $0.uuid == DongleProtocol.rxCharacteristicUUID }
        let statusCharacteristic = characteristics.first { $0.uuid == DongleProtocol.statusCharacteristicUUID }
        guard let rxCharacteristic, let statusCharacteristic else {
            throw DongleSendError.connectionFailed
        }
        return (rxCharacteristic, statusCharacteristic)
    }

    private func subscribe(_ peripheral: CBPeripheral, to status: CBCharacteristic) async throws {
        queue.sync { peripheral.setNotifyValue(true, for: status) }
        guard case let .notificationStateUpdated(success) = try await nextEvent(
            timeout: DongleProtocol.connectTimeout,
            matching: { if case .notificationStateUpdated = $0 { true } else { false } },
        ), success else {
            throw DongleSendError.connectionFailed
        }
        Logger.application.debug("Dongle status subscribed")
    }

    /// Waits for the next event that matches. A disconnect stops the send, and a status
    /// notification (which can arrive early, if the dongle rejects a message before all of it is
    /// written) ends it with that status by throwing `DongleStatusReceived`.
    ///
    private func nextEvent(
        timeout: TimeInterval,
        matching: @escaping (DongleBLEEvent) -> Bool,
    ) async throws -> DongleBLEEvent {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0, let event = await receive(timeout: remaining) else {
                throw DongleSendError.timeout
            }
            switch event {
            case let .statusNotification(data):
                throw DongleStatusReceived(status: DongleStatus.from(data: data))
            case .disconnected:
                throw DongleSendError.connectionFailed
            case let .stateUpdated(state) where hasPoweredOn && state != .poweredOn:
                throw DongleSendError.connectionFailed
            default:
                if matching(event) { return event }
            }
        }
    }

    /// Returns the next event, or `nil` after the timeout.
    ///
    private func receive(timeout: TimeInterval) async -> DongleBLEEvent? {
        await withCheckedContinuation { continuation in
            queue.async {
                if !self.pendingEvents.isEmpty {
                    continuation.resume(returning: self.pendingEvents.removeFirst())
                    return
                }
                let id = UUID()
                self.waiter = (id, continuation)
                self.queue.asyncAfter(deadline: .now() + timeout) {
                    guard let waiter = self.waiter, waiter.id == id else { return }
                    self.waiter = nil
                    waiter.continuation.resume(returning: nil)
                }
            }
        }
    }

    /// Delivers an event. Must be called on `queue`.
    ///
    private func post(_ event: DongleBLEEvent) {
        if let waiter {
            self.waiter = nil
            waiter.continuation.resume(returning: event)
        } else {
            pendingEvents.append(event)
        }
    }
}

// MARK: - DongleStatusReceived

/// Thrown inside a `DongleBLESession` when the dongle reports a status.
///
struct DongleStatusReceived: Error {
    /// The reported status, or `nil` if it's unknown.
    let status: DongleStatus?
}

// MARK: - CBCentralManagerDelegate

extension DongleBLESession: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        post(.stateUpdated(central.state))
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber,
    ) {
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        guard self.peripheral == nil,
              localName == advertisedName || peripheral.name == advertisedName else {
            return
        }
        Logger.application.debug("Dongle found")
        central.stopScan()
        post(.discovered(peripheral))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        post(.connected)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Logger.application.debug("Dongle connection failed")
        post(.failedToConnect)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?,
    ) {
        post(.disconnected)
    }
}

// MARK: - CBPeripheralDelegate

extension DongleBLESession: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        post(.servicesDiscovered(success: error == nil))
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?,
    ) {
        post(.characteristicsDiscovered(success: error == nil))
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?,
    ) {
        guard characteristic.uuid == DongleProtocol.statusCharacteristicUUID else { return }
        post(.notificationStateUpdated(success: error == nil && characteristic.isNotifying))
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == DongleProtocol.rxCharacteristicUUID else { return }
        post(.wrote(success: error == nil))
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?,
    ) {
        guard characteristic.uuid == DongleProtocol.statusCharacteristicUUID else { return }
        let value = characteristic.value
        Logger.application.debug("Dongle status \(DongleStatus.from(data: value)?.rawValue ?? "unknown")")
        post(.statusNotification(value))
    }
}
