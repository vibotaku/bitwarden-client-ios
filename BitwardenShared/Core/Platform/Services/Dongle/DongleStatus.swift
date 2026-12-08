import Foundation

// MARK: - DongleStatus

/// The statuses a dongle reports on its `status` characteristic, as plain ASCII strings.
///
enum DongleStatus: String, CaseIterable, Equatable, Sendable {
    /// The message was decrypted, valid and typed.
    case ok = "OK" // swiftlint:disable:this identifier_name

    /// Wrong key, tampered or malformed message. Nothing was typed.
    case errDecrypt = "ERR_DECRYPT"

    /// The nonce was already used under the current key. Nothing was typed.
    case errReplay = "ERR_REPLAY"

    /// The message or text was too long. Nothing was typed.
    case errTooLong = "ERR_TOO_LONG"

    /// The text contains a character outside printable US-ASCII. Nothing was typed.
    case errCharset = "ERR_CHARSET"

    /// The dongle is still typing, or no computer is accepting its keystrokes. Nothing was typed.
    case busy = "BUSY"

    /// The error this status maps to, or `nil` for `ok`.
    var sendError: DongleSendError? {
        switch self {
        case .ok: nil
        case .errDecrypt: .dongleDecryptFailed
        case .errReplay: .dongleReplay
        case .errTooLong: .dongleTooLong
        case .errCharset: .dongleCharset
        case .busy: .dongleBusy
        }
    }

    /// Parses the raw bytes of a status notification.
    ///
    /// - Parameter data: The value of the status notification.
    /// - Returns: The status, or `nil` if it is unknown.
    ///
    static func from(data: Data?) -> DongleStatus? {
        guard let data, let text = String(data: data, encoding: .ascii) else { return nil }
        return DongleStatus(rawValue: text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)))
    }
}
