import CoreBluetooth
import Foundation

// MARK: - DongleProtocol

/// Constants for v1 of the Bitwarden to T-Dongle-S3 send protocol.
///
/// The source of truth is `docs/protocol.md` in the vibotaku/bitwarden-dongle-s3 firmware
/// repository. Keep these values in step with it.
///
enum DongleProtocol {
    // MARK: QR code

    /// The prefix and version tag of the QR code shown by the dongle (`BWD1:<id>:<key>`).
    static let qrCodePrefix = "BWD1"

    /// The prefix of the name the dongle advertises over BLE (`BWD-<id>`).
    static let advertisedNamePrefix = "BWD-"

    /// The length of the dongle's short id, in uppercase hex characters.
    static let dongleIdLength = 6

    /// The length of the base64url (unpadded) encoded session key in the QR code.
    static let encodedKeyLength = 43

    /// The length of the session key in bytes (AES-256).
    static let keyLengthBytes = 32

    // MARK: Message

    /// The first byte of every message.
    static let messageVersion: UInt8 = 0x01

    /// The AES-GCM nonce length in bytes.
    static let nonceLengthBytes = 12

    /// The AES-GCM authentication tag length in bytes.
    static let tagLengthBytes = 16

    /// The maximum number of characters the dongle accepts in one send.
    static let maxTextLength = 256

    /// The lowest character the dongle can type (space, 0x20).
    static let minPrintableScalar: UInt32 = 0x20

    /// The highest character the dongle can type (tilde, 0x7E).
    static let maxPrintableScalar: UInt32 = 0x7E

    /// The smallest valid message: version, nonce and tag around an empty ciphertext.
    static let minMessageLengthBytes = 29

    /// The largest message the dongle accepts.
    static let maxMessageLengthBytes = 1024

    /// The size of the big-endian total-length prefix at the start of the first chunk.
    static let lengthPrefixBytes = 2

    // MARK: BLE

    /// The largest ATT MTU the dongle accepts.
    static let maxMTU = 247

    /// The default ATT MTU when no larger MTU has been negotiated.
    static let defaultMTU = 23

    /// The ATT header overhead of a write request, in bytes.
    static let attWriteOverhead = 3

    /// The custom BWD GATT service.
    static let serviceUUID = CBUUID(string: "85e90001-d550-4259-ab1a-20206297538c")

    /// The `rx` characteristic (write with response) that receives the encrypted message.
    static let rxCharacteristicUUID = CBUUID(string: "85e90002-d550-4259-ab1a-20206297538c")

    /// The `status` characteristic (notify) that reports the result of a send.
    static let statusCharacteristicUUID = CBUUID(string: "85e90003-d550-4259-ab1a-20206297538c")

    // MARK: Timeouts

    /// How long to wait for Bluetooth to be ready, in seconds. This includes the time the user takes
    /// to answer the Bluetooth permission prompt the first time.
    static let bluetoothReadyTimeout: TimeInterval = 60

    /// How long to scan for the dongle, in seconds.
    static let scanTimeout: TimeInterval = 15

    /// How long to wait for each connection and setup step, in seconds.
    static let connectTimeout: TimeInterval = 15

    /// How long to wait for the status notification after the message is written, in seconds.
    /// The dongle types the text before it reports `OK`, which takes a few seconds for long text.
    static let statusTimeout: TimeInterval = 15

    // MARK: Methods

    /// Builds the advertised BLE name for the dongle with the given id.
    ///
    /// - Parameter dongleId: The dongle's short id.
    /// - Returns: The name the dongle advertises, `BWD-<id>`.
    ///
    static func advertisedName(dongleId: String) -> String {
        "\(advertisedNamePrefix)\(dongleId)"
    }

    /// Builds the AES-GCM additional authenticated data for the dongle with the given id.
    ///
    /// - Parameter dongleId: The dongle's short id.
    /// - Returns: The ASCII bytes of `BWD1:<id>`.
    ///
    static func additionalAuthenticatedData(dongleId: String) -> Data {
        Data("\(qrCodePrefix):\(dongleId)".utf8)
    }
}
