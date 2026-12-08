import CryptoKit
import Foundation

// MARK: - DongleMessageCodec

/// Builds the encrypted messages and the BLE frames of the dongle send protocol.
///
/// Every function here is pure, so the encoding can be checked against the protocol's test vector.
///
enum DongleMessageCodec {
    /// The message lengths the dongle accepts.
    static let messageLengthRange = DongleProtocol.minMessageLengthBytes ... DongleProtocol.maxMessageLengthBytes

    /// Checks whether the dongle can type the text.
    ///
    /// - Parameter text: The text to send.
    /// - Returns: The reason the dongle can't type it, or `nil` if it can.
    ///
    static func validate(text: String) -> DongleSendError? {
        let scalars = text.unicodeScalars
        if scalars.isEmpty {
            return .emptyText
        }
        if scalars.count > DongleProtocol.maxTextLength {
            return .textTooLong
        }
        let printable = DongleProtocol.minPrintableScalar ... DongleProtocol.maxPrintableScalar
        if scalars.contains(where: { !printable.contains($0.value) }) {
            return .unsupportedCharacters
        }
        return nil
    }

    /// Builds the UTF-8 JSON plaintext, `{"t":"u"|"p","v":"<text>","ts":<unix seconds>}`.
    ///
    /// The text must already have passed `validate(text:)`, so only `"` and `\` need escaping.
    ///
    /// - Parameters:
    ///   - field: The field being sent.
    ///   - text: The text to send.
    ///   - timestamp: The phone's clock, in unix seconds.
    /// - Returns: The JSON plaintext bytes.
    ///
    static func buildPlaintext(field: DongleField, text: String, timestamp: Int64) -> Data {
        var json = "{\"t\":\"\(field.protocolValue)\",\"v\":\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": json += "\\\""
            case "\\": json += "\\\\"
            default: json.unicodeScalars.append(scalar)
            }
        }
        json += "\",\"ts\":\(timestamp)}"
        return Data(json.utf8)
    }

    /// Encrypts the plaintext for the dongle in the QR code with the given nonce.
    ///
    /// - Parameters:
    ///   - plaintext: The JSON plaintext.
    ///   - qrCode: The scanned dongle QR code, which holds the dongle id and session key.
    ///   - nonce: A fresh 12-byte nonce.
    /// - Returns: `version(1)=0x01 | nonce(12) | AES-256-GCM ciphertext + tag(16)`.
    ///
    static func encrypt(plaintext: Data, qrCode: DongleQRCode, nonce: Data) throws -> Data {
        let sealedBox = try AES.GCM.seal(
            plaintext,
            using: SymmetricKey(data: qrCode.sessionKey),
            nonce: AES.GCM.Nonce(data: nonce),
            authenticating: DongleProtocol.additionalAuthenticatedData(dongleId: qrCode.dongleId),
        )
        var message = Data([DongleProtocol.messageVersion])
        message.append(nonce)
        message.append(sealedBox.ciphertext)
        message.append(sealedBox.tag)
        return message
    }

    /// Splits the message into the writes for the `rx` characteristic: the message is prefixed with
    /// its length as 2 big-endian bytes, and the result is cut into pieces of at most
    /// `maxChunkSize` bytes.
    ///
    /// - Parameters:
    ///   - message: The encrypted message.
    ///   - maxChunkSize: The largest write, the negotiated MTU minus 3.
    /// - Returns: The chunks to write, in order.
    ///
    static func frame(message: Data, maxChunkSize: Int) -> [Data] {
        precondition(maxChunkSize >= DongleProtocol.lengthPrefixBytes, "Chunk size too small")
        precondition(messageLengthRange.contains(message.count), "Invalid message length")
        var frame = Data([UInt8(message.count >> 8 & 0xFF), UInt8(message.count & 0xFF)])
        frame.append(message)
        return stride(from: 0, to: frame.count, by: maxChunkSize).map { start in
            Data(frame[start ..< min(start + maxChunkSize, frame.count)])
        }
    }
}
