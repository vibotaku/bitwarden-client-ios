import AVFoundation
import BitwardenResources
import Foundation

// MARK: - DongleSendState

/// The state of the screen that scans a T-Dongle-S3's QR code and sends a login field to it.
///
/// It never holds the credential or the dongle's key.
///
struct DongleSendState: Equatable {
    // MARK: Properties

    /// The camera session used to scan the QR code, once the camera has started.
    var cameraSession: AVCaptureSession?

    /// The id of the cipher whose field is sent.
    let cipherId: String

    /// The field that is sent.
    let field: DongleField

    /// Whether the device has a close-up (ultra-wide) camera, so the camera toggle is shown.
    var isCloseUpAvailable = false

    /// The camera in use.
    var lens: DongleCameraLens = .normal

    /// A URL to open, such as the app's settings.
    var url: URL?

    // MARK: Computed Properties

    /// The hint about focusing, shown under the instructions.
    var cameraHint: String {
        isCloseUpAvailable ? Localizations.tapToFocusTryCloseUpIfTheCodeLooksBlurry : Localizations.tapToFocus
    }

    /// The title of the screen.
    var navigationTitle: String {
        switch field {
        case .username: Localizations.sendUsernameToDongle
        case .password: Localizations.sendPasswordToDongle
        }
    }
}
