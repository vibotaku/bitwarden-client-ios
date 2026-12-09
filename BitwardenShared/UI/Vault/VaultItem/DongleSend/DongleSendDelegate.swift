import BitwardenKit
import BitwardenResources

// MARK: - DongleSendDelegate

/// An object that is notified when a field was sent to a T-Dongle-S3.
///
@MainActor
protocol DongleSendDelegate: AnyObject {
    /// Called after the dongle typed the field and the scan screen was dismissed.
    ///
    /// - Parameter field: The field that was sent.
    ///
    func dongleSendCompleted(field: DongleField)
}

// MARK: - DongleSendToastDelegate

/// A `DongleSendDelegate` that shows a toast with the given closure.
///
@MainActor
final class DongleSendToastDelegate: DongleSendDelegate {
    /// The closure that displays a toast.
    private let handleDisplayToast: (Toast) -> Void

    /// Creates a new `DongleSendToastDelegate`.
    ///
    /// - Parameter handleDisplayToast: The closure that displays a toast.
    ///
    init(handleDisplayToast: @escaping (Toast) -> Void) {
        self.handleDisplayToast = handleDisplayToast
    }

    func dongleSendCompleted(field: DongleField) {
        handleDisplayToast(Toast(title: field.sentMessage))
    }
}

extension DongleField {
    /// The toast shown after this field was sent.
    var sentMessage: String {
        switch self {
        case .username: Localizations.usernameSent
        case .password: Localizations.passwordSent
        }
    }
}
