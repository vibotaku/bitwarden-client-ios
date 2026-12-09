import XCTest

@testable import BitwardenShared

final class DongleStatusTests: BitwardenTestCase {
    // MARK: Tests

    /// `from(data:)` parses every known status.
    func test_status_fromData() {
        XCTAssertEqual(DongleStatus.from(data: Data("OK".utf8)), .ok)
        XCTAssertEqual(DongleStatus.from(data: Data("ERR_DECRYPT".utf8)), .errDecrypt)
        XCTAssertEqual(DongleStatus.from(data: Data("ERR_REPLAY".utf8)), .errReplay)
        XCTAssertEqual(DongleStatus.from(data: Data("ERR_TOO_LONG".utf8)), .errTooLong)
        XCTAssertEqual(DongleStatus.from(data: Data("ERR_CHARSET".utf8)), .errCharset)
        XCTAssertEqual(DongleStatus.from(data: Data("BUSY".utf8)), .busy)
    }

    /// `from(data:)` returns `nil` for unknown or missing statuses.
    func test_status_fromData_unknown() {
        XCTAssertNil(DongleStatus.from(data: nil))
        XCTAssertNil(DongleStatus.from(data: Data()))
        XCTAssertNil(DongleStatus.from(data: Data("ok".utf8)))
        XCTAssertNil(DongleStatus.from(data: Data("NOPE".utf8)))
    }

    /// `sendError` maps every error status to an error, and `OK` to none.
    func test_status_sendError() {
        XCTAssertNil(DongleStatus.ok.sendError)
        XCTAssertEqual(DongleStatus.errDecrypt.sendError, .dongleDecryptFailed)
        XCTAssertEqual(DongleStatus.errReplay.sendError, .dongleReplay)
        XCTAssertEqual(DongleStatus.errTooLong.sendError, .dongleTooLong)
        XCTAssertEqual(DongleStatus.errCharset.sendError, .dongleCharset)
        XCTAssertEqual(DongleStatus.busy.sendError, .dongleBusy)
    }

    /// `protocolValue` returns the `t` value of the message plaintext.
    func test_field_protocolValue() {
        XCTAssertEqual(DongleField.username.protocolValue, "u")
        XCTAssertEqual(DongleField.password.protocolValue, "p")
    }
}
