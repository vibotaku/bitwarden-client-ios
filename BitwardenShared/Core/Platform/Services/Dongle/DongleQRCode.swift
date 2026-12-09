import Foundation

// MARK: - DongleQRCode

/// The contents of the QR code shown on a dongle's screen, `BWD1:<id>:<key>`.
///
struct DongleQRCode: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    // MARK: Properties

    /// The dongle's short id (6 uppercase hex characters).
    let dongleId: String

    /// The dongle's current 32-byte AES-256 session key.
    let sessionKey: Data

    /// The BLE name the dongle advertises.
    var advertisedName: String {
        DongleProtocol.advertisedName(dongleId: dongleId)
    }

    /// A description that never includes the key, so it can't leak into logs or crash reports.
    var description: String {
        "DongleQRCode(dongleId: \(dongleId), sessionKey: <redacted>)"
    }

    /// A debug description that never includes the key.
    var debugDescription: String {
        description
    }

    // MARK: Initialization

    /// Creates a `DongleQRCode` from its parts.
    ///
    /// - Parameters:
    ///   - dongleId: The dongle's short id.
    ///   - sessionKey: The 32-byte session key.
    ///
    init(dongleId: String, sessionKey: Data) {
        self.dongleId = dongleId
        self.sessionKey = sessionKey
    }

    /// Parses the text of a dongle QR code (`BWD1:<id>:<key>`).
    ///
    /// Returns `nil` if the text is not a valid v1 dongle QR code: it must have exactly three
    /// `:`-separated parts, the `BWD1` prefix, a 6 character uppercase hex id and a 43 character
    /// unpadded base64url key that decodes to exactly 32 bytes.
    ///
    /// - Parameter content: The text of the scanned QR code.
    ///
    init?(content: String) {
        let parts = content
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ":", omittingEmptySubsequences: false)
            .map(String.init)
        guard parts.count == 3, parts[0] == DongleProtocol.qrCodePrefix else { return nil }

        let dongleId = parts[1]
        let hexDigits = Set("0123456789ABCDEF")
        guard dongleId.count == DongleProtocol.dongleIdLength,
              dongleId.allSatisfy({ hexDigits.contains($0) }) else {
            return nil
        }

        let encodedKey = parts[2]
        let base64URLCharacters = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        guard encodedKey.count == DongleProtocol.encodedKeyLength,
              encodedKey.allSatisfy({ base64URLCharacters.contains($0) }),
              let key = Data(base64URLEncodedUnpadded: encodedKey),
              key.count == DongleProtocol.keyLengthBytes else {
            return nil
        }

        self.init(dongleId: dongleId, sessionKey: key)
    }
}
