import Foundation

// MARK: - DongleSendError

/// The reasons a send to a dongle can fail. None of these carry the credential or the key.
///
enum DongleSendError: Error, Equatable, Sendable {
    /// The field is empty, so there is nothing to send.
    case emptyText

    /// The text is longer than the dongle accepts.
    case textTooLong

    /// The text has a character the dongle cannot type (only printable US-ASCII is supported).
    case unsupportedCharacters

    /// The device has no Bluetooth Low Energy support.
    case bluetoothUnavailable

    /// Bluetooth is turned off.
    case bluetoothDisabled

    /// The Bluetooth permission was not granted.
    case bluetoothPermissionDenied

    /// No dongle advertising the scanned id was found.
    case dongleNotFound

    /// Connecting to the dongle or setting up the connection failed.
    case connectionFailed

    /// The dongle did not report a status in time.
    case timeout

    /// The dongle could not decrypt the message, usually because its key changed.
    case dongleDecryptFailed

    /// The dongle has already seen this message.
    case dongleReplay

    /// The dongle rejected the text as too long.
    case dongleTooLong

    /// The dongle rejected a character in the text.
    case dongleCharset

    /// The dongle is still typing a previous message.
    case dongleBusy

    /// The dongle sent a status the app does not know.
    case dongleUnknownStatus
}
