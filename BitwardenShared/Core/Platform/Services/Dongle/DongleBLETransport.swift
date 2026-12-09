import BitwardenKit
import CoreBluetooth
import Foundation
import OSLog

// MARK: - DongleBLETransport

/// Delivers an already encrypted message to a dongle over Bluetooth Low Energy.
///
protocol DongleBLETransport { // sourcery: AutoMockable
    /// Scans for the dongle advertising the given name, connects, subscribes to its status, writes
    /// the length-prefixed message, waits for the status notification and disconnects.
    ///
    /// - Parameters:
    ///   - advertisedName: The name the dongle advertises, `BWD-<id>`.
    ///   - message: The encrypted message.
    /// - Returns: The status the dongle reported.
    /// - Throws: A `DongleSendError` if the send couldn't complete.
    ///
    func send(advertisedName: String, message: Data) async throws -> DongleStatus
}

// MARK: - DefaultDongleBLETransport

/// The CoreBluetooth implementation of `DongleBLETransport`.
///
/// It never logs the message or any part of it; only the names of protocol events are logged.
///
final class DefaultDongleBLETransport: DongleBLETransport {
    func send(advertisedName: String, message: Data) async throws -> DongleStatus {
        let session = DongleBLESession(advertisedName: advertisedName)
        defer { session.close() }
        do {
            return try await session.send(message: message)
        } catch let received as DongleStatusReceived {
            guard let status = received.status else { throw DongleSendError.dongleUnknownStatus }
            return status
        }
    }
}
