import Foundation

// MARK: - DongleField

/// The login field that is sent to a dongle.
///
public enum DongleField: Equatable, Hashable, Sendable {
    /// The login's username.
    case username

    /// The login's password.
    case password

    /// The value of the `t` key in the message's JSON plaintext.
    var protocolValue: String {
        switch self {
        case .username: "u"
        case .password: "p"
        }
    }
}
