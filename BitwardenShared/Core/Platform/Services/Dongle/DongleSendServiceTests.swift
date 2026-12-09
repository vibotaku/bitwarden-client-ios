import BitwardenKit
import BitwardenKitMocks
import XCTest

@testable import BitwardenShared
@testable import BitwardenSharedMocks

final class DongleSendServiceTests: BitwardenTestCase {
    // MARK: Properties

    var qrCode: DongleQRCode!
    var subject: DefaultDongleSendService!
    var timeProvider: MockTimeProvider!
    var transport: MockDongleBLETransport!

    // MARK: Setup & Teardown

    override func setUp() {
        super.setUp()
        qrCode = DongleQRCode(dongleId: "A1B2C3", sessionKey: Data(0 ... 31))
        timeProvider = MockTimeProvider(.mockTime(Date(timeIntervalSince1970: 1_700_000_000)))
        transport = MockDongleBLETransport()
        subject = DefaultDongleSendService(
            nonceGenerator: { Data(0 ... 11) },
            timeProvider: timeProvider,
            transport: transport,
        )
    }

    override func tearDown() {
        super.tearDown()
        qrCode = nil
        subject = nil
        timeProvider = nil
        transport = nil
    }

    // MARK: Tests

    /// `send` encrypts the text as the protocol's test vector and sends it to the advertised name.
    func test_send_testVector() async throws {
        transport.sendReturnValue = .ok
        let status = try await subject.send(text: "bwd-test-123", field: .username, to: qrCode)

        XCTAssertEqual(status, .ok)
        XCTAssertEqual(transport.sendReceivedArguments?.advertisedName, "BWD-A1B2C3")
        let message = try XCTUnwrap(transport.sendReceivedArguments?.message)
        XCTAssertEqual(message.count, 73)
        XCTAssertEqual(
            message.map { String(format: "%02x", $0) }.joined(),
            "01000102030405060708090a0b3c20a239ffc7b739a163e1a98bcb1a1ae7fbf351830f724d"
                + "0a54c7a93f1d73903b2199cc9ff122a844944f90a8b3b1fc5c9855e21a62cb867c0964b8",
        )
    }

    /// `send` returns the dongle's error statuses.
    func test_send_errorStatus() async throws {
        transport.sendReturnValue = .busy
        let status = try await subject.send(text: "pw", field: .password, to: qrCode)
        XCTAssertEqual(status, .busy)
    }

    /// `send` rejects invalid text without touching Bluetooth.
    func test_send_invalidText() async {
        await assertAsyncThrows(error: DongleSendError.emptyText) {
            _ = try await subject.send(text: "", field: .password, to: qrCode)
        }
        await assertAsyncThrows(error: DongleSendError.unsupportedCharacters) {
            _ = try await subject.send(text: "pässword", field: .password, to: qrCode)
        }
        await assertAsyncThrows(error: DongleSendError.textTooLong) {
            _ = try await subject.send(text: String(repeating: "a", count: 257), field: .password, to: qrCode)
        }
        XCTAssertFalse(transport.sendCalled)
    }

    /// `send` rethrows transport errors.
    func test_send_transportError() async {
        transport.sendThrowableError = DongleSendError.dongleNotFound
        await assertAsyncThrows(error: DongleSendError.dongleNotFound) {
            _ = try await subject.send(text: "user", field: .username, to: qrCode)
        }
    }

    /// `randomNonce` returns 12 fresh bytes.
    func test_randomNonce() {
        let first = DefaultDongleSendService.randomNonce()
        let second = DefaultDongleSendService.randomNonce()
        XCTAssertEqual(first.count, 12)
        XCTAssertNotEqual(first, second)
    }
}
