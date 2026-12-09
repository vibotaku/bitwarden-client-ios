import CoreGraphics

// MARK: - DongleSendEffect

/// Effects that can be processed by a `DongleSendProcessor`.
///
enum DongleSendEffect: Equatable {
    /// The scan view appeared: start the camera and wait for a QR code.
    case appeared

    /// The scan view disappeared: stop the camera.
    case disappeared

    /// The camera preview was tapped: focus there.
    ///
    /// - Parameter devicePoint: The tapped point in the camera's coordinates, from (0, 0) to (1, 1).
    ///
    case focusTapped(devicePoint: CGPoint)

    /// The user picked the close-up or normal camera.
    case lensSelected(DongleCameraLens)

    /// A QR code was scanned. Its content holds the dongle's key, so it's never stored in the state
    /// or logged.
    case qrCodeScanned(String)
}

// MARK: - CustomStringConvertible

extension DongleSendEffect: CustomStringConvertible, CustomDebugStringConvertible {
    /// A description that never includes the scanned QR code.
    var description: String {
        switch self {
        case .appeared: "appeared"
        case .disappeared: "disappeared"
        case let .focusTapped(devicePoint): "focusTapped(\(devicePoint))"
        case let .lensSelected(lens): "lensSelected(\(lens))"
        case .qrCodeScanned: "qrCodeScanned(<redacted>)"
        }
    }

    /// A debug description that never includes the scanned QR code.
    var debugDescription: String {
        description
    }
}
