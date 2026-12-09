import CryptoKit
import XCTest

@testable import BitwardenShared

final class DongleMessageCodecTests: BitwardenTestCase {
    // MARK: Properties

    /// The protocol's test vector QR code: key 0x00..0x1f, id `A1B2C3`.
    let vectorQRCode = DongleQRCode(dongleId: "A1B2C3", sessionKey: Data(0 ... 31))

    /// The protocol's test vector nonce.
    let vectorNonce = Data(0 ... 11)

    /// The protocol's test vector plaintext.
    let vectorPlaintext = #"{"t":"u","v":"bwd-test-123","ts":1700000000}"#

    /// The protocol's expected 73-byte message, from `docs/protocol.md`.
    let vectorMessageHex = "01000102030405060708090a0b3c20a239ffc7b739a163e1a98bcb1a1ae7fbf351830f724d"
        + "0a54c7a93f1d73903b2199cc9ff122a844944f90a8b3b1fc5c9855e21a62cb867c0964b8"

    // MARK: Tests

    /// `buildPlaintext` builds the test vector's plaintext.
    func test_buildPlaintext_testVector() {
        let plaintext = DongleMessageCodec.buildPlaintext(
            field: .username,
            text: "bwd-test-123",
            timestamp: 1_700_000_000,
        )
        XCTAssertEqual(String(data: plaintext, encoding: .utf8), vectorPlaintext)
    }

    /// `buildPlaintext` uses `p` for passwords and escapes quotes and backslashes.
    func test_buildPlaintext_passwordEscapes() throws {
        let plaintext = DongleMessageCodec.buildPlaintext(field: .password, text: #"a"b\c/d"#, timestamp: 42)
        XCTAssertEqual(String(data: plaintext, encoding: .utf8), #"{"t":"p","v":"a\"b\\c/d","ts":42}"#)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: plaintext) as? [String: Any])
        XCTAssertEqual(json["v"] as? String, #"a"b\c/d"#)
    }

    /// `encrypt` matches the protocol's known-answer test vector.
    func test_encrypt_testVector() throws {
        let message = try DongleMessageCodec.encrypt(
            plaintext: Data(vectorPlaintext.utf8),
            qrCode: vectorQRCode,
            nonce: vectorNonce,
        )
        XCTAssertEqual(message.count, 73)
        XCTAssertEqual(message.hexString, vectorMessageHex)
    }

    /// `encrypt` output decrypts with the key and the AAD, and fails with a different AAD.
    func test_encrypt_roundTrip() throws {
        let message = try DongleMessageCodec.encrypt(
            plaintext: Data("hello".utf8),
            qrCode: vectorQRCode,
            nonce: vectorNonce,
        )
        XCTAssertEqual(message.first, 0x01)
        let box = try AES.GCM.SealedBox(combined: message.dropFirst())
        let key = SymmetricKey(data: vectorQRCode.sessionKey)
        let opened = try AES.GCM.open(box, using: key, authenticating: Data("BWD1:A1B2C3".utf8))
        XCTAssertEqual(opened, Data("hello".utf8))
        XCTAssertThrowsError(try AES.GCM.open(box, using: key, authenticating: Data("BWD1:A1B2C4".utf8)))
    }

    /// `frame` prefixes the big-endian length; the test vector's frame starts with `0049`.
    func test_frame_testVector() throws {
        let message = try XCTUnwrap(Data(hexString: vectorMessageHex))
        let chunks = DongleMessageCodec.frame(message: message, maxChunkSize: 244)
        XCTAssertEqual(chunks.count, 1)
        XCTAssertEqual(chunks[0].hexString, "0049" + vectorMessageHex)
    }

    /// `frame` splits the frame into chunks of at most the given size, in order.
    func test_frame_chunks() throws {
        let message = try XCTUnwrap(Data(hexString: vectorMessageHex))
        let chunks = DongleMessageCodec.frame(message: message, maxChunkSize: 20)
        XCTAssertEqual(chunks.map(\.count), [20, 20, 20, 15])
        XCTAssertEqual(chunks.reduce(Data(), +).hexString, "0049" + vectorMessageHex)
    }

    /// `frame` encodes lengths above 255 in both bytes.
    func test_frame_longMessage() {
        let message = Data(repeating: 0xAB, count: 300)
        let chunks = DongleMessageCodec.frame(message: message, maxChunkSize: 244)
        XCTAssertEqual(chunks.map(\.count), [244, 58])
        XCTAssertEqual(chunks[0].prefix(2), Data([0x01, 0x2C]))
    }

    /// `validate(text:)` accepts printable US-ASCII up to 256 characters.
    func test_validate_valid() {
        XCTAssertNil(DongleMessageCodec.validate(text: "a"))
        XCTAssertNil(DongleMessageCodec.validate(text: " !~\"\\azAZ09"))
        XCTAssertNil(DongleMessageCodec.validate(text: String(repeating: "x", count: 256)))
    }

    /// `validate(text:)` rejects empty, too long and non-printable text.
    func test_validate_invalid() {
        XCTAssertEqual(DongleMessageCodec.validate(text: ""), .emptyText)
        XCTAssertEqual(DongleMessageCodec.validate(text: String(repeating: "x", count: 257)), .textTooLong)
        XCTAssertEqual(DongleMessageCodec.validate(text: "tab\there"), .unsupportedCharacters)
        XCTAssertEqual(DongleMessageCodec.validate(text: "new\nline"), .unsupportedCharacters)
        XCTAssertEqual(DongleMessageCodec.validate(text: "café"), .unsupportedCharacters)
        XCTAssertEqual(DongleMessageCodec.validate(text: "\u{7F}"), .unsupportedCharacters)
        XCTAssertEqual(DongleMessageCodec.validate(text: "🔑"), .unsupportedCharacters)
    }
}

// MARK: - Data + Hex

private extension Data {
    /// The data as lowercase hex.
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }

    /// Decodes hex text.
    init?(hexString: String) {
        guard hexString.count.isMultiple(of: 2) else { return nil }
        var bytes = [UInt8]()
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index ..< next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}
