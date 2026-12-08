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

    /// A URL to open, such as the app's settings.
    var url: URL?

    // MARK: Computed Properties

    /// The title of the screen.
    var navigationTitle: String {
        switch field {
        case .username: Localizations.sendUsernameToDongle
        case .password: Localizations.sendPasswordToDongle
        }
    }
}
