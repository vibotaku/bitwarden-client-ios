import AVFoundation
import Combine
import CoreGraphics

// MARK: - DongleCameraService

/// A service that runs the back camera to scan a T-Dongle-S3's small QR code.
///
/// Unlike `CameraService`, it picks the camera for close-up scanning, sets the zoom and focus for
/// a tiny code, and can switch between the close-up and normal cameras. Camera permission is still
/// handled by `CameraService`.
///
protocol DongleCameraService: AnyObject { // sourcery: AutoMockable
    /// Moves the focus to a point of the camera image.
    ///
    /// - Parameter devicePoint: The point in the camera's coordinates, from (0, 0) at the top left
    ///   to (1, 1) at the bottom right of the unrotated image.
    ///
    func focus(at devicePoint: CGPoint)

    /// The publisher for the QR codes the camera reads.
    ///
    /// - Returns: An async sequence of scan results.
    ///
    func getScanResultPublisher() -> AsyncPublisher<AnyPublisher<ScanResult?, Never>>

    /// Whether the device has an ultra-wide camera, so the close-up camera can be chosen.
    ///
    /// - Returns: `true` if the close-up camera is available.
    ///
    func isCloseUpAvailable() -> Bool

    /// Starts the camera.
    ///
    /// - Parameter lens: The camera to start with.
    /// - Returns: The running capture session, for the preview.
    ///
    func startCameraSession(lens: DongleCameraLens) async throws -> AVCaptureSession

    /// Stops the camera.
    ///
    func stopCameraSession()

    /// Switches the running camera to another lens.
    ///
    /// - Parameter lens: The camera to switch to.
    ///
    func switchLens(to lens: DongleCameraLens) async throws
}

// MARK: - DongleCameraServiceError

/// The errors thrown by a `DongleCameraService`.
///
enum DongleCameraServiceError: Error, Equatable {
    /// The requested camera isn't on this device.
    case cameraUnavailable

    /// The camera couldn't be added to the capture session.
    case unableToAddInput

    /// The QR code reader couldn't be added to the capture session.
    case unableToStartScanning
}

// MARK: - DefaultDongleCameraService

/// The default `DongleCameraService`.
///
final class DefaultDongleCameraService: NSObject, @unchecked Sendable {
    // MARK: Constants

    /// The camera types tried for the normal camera, best first. The multi-lens cameras let iOS
    /// switch to the ultra-wide camera for macro on its own when the code is too close.
    static let normalDeviceTypes: [AVCaptureDevice.DeviceType] = [
        .builtInTripleCamera,
        .builtInDualWideCamera,
        .builtInWideAngleCamera,
    ]

    // MARK: Private Properties

    /// The current camera input. Only used on `sessionQueue`.
    private var videoInput: AVCaptureDeviceInput?

    /// The running capture session. Only used on `sessionQueue`.
    private var session: AVCaptureSession?

    /// The serial queue that configures the capture session, off the main thread.
    private let sessionQueue = DispatchQueue(label: "com.bitwarden.dongleCamera", qos: .userInitiated)

    /// The subject that publishes the QR codes the camera reads.
    private var scanResultsSubject = CurrentValueSubject<ScanResult?, Never>(nil)

    // MARK: Private Methods

    /// The camera device for a lens.
    ///
    /// - Parameter lens: The lens.
    /// - Returns: The device, or `nil` if the device has no such camera.
    ///
    private func device(for lens: DongleCameraLens) -> AVCaptureDevice? {
        switch lens {
        case .closeUp:
            AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
        case .normal:
            Self.normalDeviceTypes.lazy
                .compactMap { AVCaptureDevice.default($0, for: .video, position: .back) }
                .first
        }
    }

    /// Replaces the session's camera input with the camera for a lens, and sets it up for
    /// scanning. Must be called on `sessionQueue`, inside a session configuration.
    ///
    /// - Parameters:
    ///   - lens: The lens to use.
    ///   - session: The capture session.
    ///
    private func setInput(for lens: DongleCameraLens, in session: AVCaptureSession) throws {
        guard let device = device(for: lens) else { throw DongleCameraServiceError.cameraUnavailable }
        let newInput = try AVCaptureDeviceInput(device: device)

        let oldInput = videoInput.flatMap { session.inputs.contains($0) ? $0 : nil }
        if let oldInput { session.removeInput(oldInput) }
        guard session.canAddInput(newInput) else {
            if let oldInput, session.canAddInput(oldInput) { session.addInput(oldInput) }
            throw DongleCameraServiceError.unableToAddInput
        }
        session.addInput(newInput)
        videoInput = newInput

        try configure(device, for: lens)
    }

    /// Sets the zoom, focus and lens switching of a camera for scanning a small QR code.
    ///
    /// - Parameters:
    ///   - device: The camera.
    ///   - lens: The lens the camera is used as.
    ///
    private func configure(_ device: AVCaptureDevice, for lens: DongleCameraLens) throws {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        if device.isVirtualDevice, device.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported {
            // Let iOS move to the ultra-wide camera for macro on its own.
            device.setPrimaryConstituentDeviceSwitchingBehavior(.auto, restrictedSwitchingBehaviorConditions: [])
        }
        if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }
        if device.isAutoFocusRangeRestrictionSupported {
            device.autoFocusRangeRestriction = .near
        }

        // On a multi-lens camera, a zoom factor of 1 is the ultra-wide camera, and the first
        // switch-over factor is where the wide camera takes over.
        let wideZoomFactor = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) }
        let dimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let fillFraction = dimensions.width > 0 ? Float(dimensions.height) / Float(dimensions.width) : 0
        device.videoZoomFactor = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: Float(device.minimumFocusDistance),
            fieldOfViewDegrees: device.activeFormat.videoFieldOfView,
            fillFraction: fillFraction,
            minimumZoomFactor: lens == .normal ? (wideZoomFactor ?? 1) : 1,
            maximumZoomFactor: device.maxAvailableVideoZoomFactor,
        )
    }

    /// Runs a throwing block on `sessionQueue` and returns its result.
    ///
    private func onSessionQueue<T>(_ block: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                continuation.resume(with: Result { try block() })
            }
        }
    }
}

// MARK: - DefaultDongleCameraService + DongleCameraService

extension DefaultDongleCameraService: DongleCameraService {
    func focus(at devicePoint: CGPoint) {
        sessionQueue.async { [weak self] in
            guard let device = self?.videoInput?.device,
                  (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = devicePoint
            }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = devicePoint
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
            }
        }
    }

    func getScanResultPublisher() -> AsyncPublisher<AnyPublisher<ScanResult?, Never>> {
        scanResultsSubject.eraseToAnyPublisher().values
    }

    func isCloseUpAvailable() -> Bool {
        device(for: .closeUp) != nil
    }

    func startCameraSession(lens: DongleCameraLens) async throws -> AVCaptureSession {
        scanResultsSubject = .init(nil)
        return try await onSessionQueue { [self] in
            let session = AVCaptureSession()
            session.beginConfiguration()
            do {
                try setInput(for: lens, in: session)
                let metadataOutput = AVCaptureMetadataOutput()
                guard session.canAddOutput(metadataOutput) else {
                    throw DongleCameraServiceError.unableToStartScanning
                }
                session.addOutput(metadataOutput)
                metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
                metadataOutput.metadataObjectTypes = [.qr]
                session.commitConfiguration()
            } catch {
                session.commitConfiguration()
                videoInput = nil
                throw error
            }
            session.startRunning()
            self.session = session
            return session
        }
    }

    func stopCameraSession() {
        sessionQueue.async { [weak self] in
            guard let self, let session else { return }
            session.stopRunning()
            session.outputs.forEach(session.removeOutput)
            session.inputs.forEach(session.removeInput)
            self.session = nil
            videoInput = nil
        }
    }

    func switchLens(to lens: DongleCameraLens) async throws {
        try await onSessionQueue { [self] in
            guard let session else { throw DongleCameraServiceError.cameraUnavailable }
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            try setInput(for: lens, in: session)
        }
    }
}

// MARK: - AVCaptureMetadataOutputObjectsDelegate

extension DefaultDongleCameraService: AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection,
    ) {
        for case let code as AVMetadataMachineReadableCodeObject in metadataObjects
            where code.type == .qr {
            guard let content = code.stringValue else { continue }
            scanResultsSubject.send(ScanResult(content: content, codeType: code.type))
        }
    }
}
