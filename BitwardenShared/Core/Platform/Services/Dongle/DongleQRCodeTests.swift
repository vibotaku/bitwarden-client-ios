import XCTest

@testable import BitwardenShared

final class DongleQRCodeTests: BitwardenTestCase {
    // MARK: Properties

    /// The test vector's key, bytes 0x00 through 0x1f.
    let vectorKey = Data(0 ... 31)

    /// The test vector's key, encoded as unpadded base64url.
    let vectorEncodedKey = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

    // MARK: Tests

    /// `init(content:)` parses a valid QR code.
    func test_qrCode_init_valid() throws {
        let subject = try XCTUnwrap(DongleQRCode(content: "BWD1:A1B2C3:\(vectorEncodedKey)"))
        XCTAssertEqual(subject.dongleId, "A1B2C3")
        XCTAssertEqual(subject.sessionKey, vectorKey)
        XCTAssertEqual(subject.advertisedName, "BWD-A1B2C3")
    }

    /// `init(content:)` decodes the base64url alphabet (`-` and `_`).
    func test_qrCode_init_base64URLAlphabet() throws {
        let subject = try XCTUnwrap(
            DongleQRCode(content: "BWD1:4F2E91:3q2-7wAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA_"),
        )
        XCTAssertEqual(subject.sessionKey.prefix(4), Data([0xDE, 0xAD, 0xBE, 0xEF]))
        XCTAssertEqual(subject.sessionKey.count, 32)
    }

    /// `init(content:)` trims surrounding whitespace.
    func test_qrCode_init_trimsWhitespace() {
        XCTAssertNotNil(DongleQRCode(content: " BWD1:A1B2C3:\(vectorEncodedKey)\n"))
    }

    /// `init(content:)` rejects anything that isn't a v1 dongle QR code.
    func test_qrCode_init_invalid() {
        let invalid = [
            "",
            "otpauth://totp/Example?secret=JBSWY3DPEHPK3PXP",
            "BWD2:A1B2C3:\(vectorEncodedKey)",
            "bwd1:A1B2C3:\(vectorEncodedKey)",
            "BWD1:a1b2c3:\(vectorEncodedKey)",
            "BWD1:A1B2C:\(vectorEncodedKey)",
            "BWD1:A1B2C3D:\(vectorEncodedKey)",
            "BWD1:G1B2C3:\(vectorEncodedKey)",
            "BWD1:A1B2C3:\(vectorEncodedKey.dropLast())",
            "BWD1:A1B2C3:\(vectorEncodedKey)A",
            "BWD1:A1B2C3:\(vectorEncodedKey)=",
            "BWD1:A1B2C3:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh+",
            "BWD1:A1B2C3:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8:extra",
            "BWD1:A1B2C3",
            "BWD1::\(vectorEncodedKey)",
        ]
        for content in invalid {
            XCTAssertNil(DongleQRCode(content: content), "Expected \(content) to be rejected")
        }
    }

    /// The description of a QR code never contains the key.
    func test_qrCode_description_redactsKey() throws {
        let subject = try XCTUnwrap(DongleQRCode(content: "BWD1:A1B2C3:\(vectorEncodedKey)"))
        XCTAssertFalse(subject.description.contains(vectorEncodedKey))
        XCTAssertFalse(String(describing: subject).contains("AAECAw"))
        XCTAssertFalse(String(reflecting: subject).contains("AAECAw"))
        XCTAssertTrue(subject.description.contains("<redacted>"))
    }
}
