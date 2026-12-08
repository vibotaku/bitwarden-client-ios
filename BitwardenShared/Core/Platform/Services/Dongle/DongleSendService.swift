import BitwardenKit
import Foundation

// MARK: - DongleSendService

/// A service that sends a login field to a T-Dongle-S3, which types it as a USB keyboard.
///
protocol DongleSendService { // sourcery: AutoMockable
    /// Validates the text, encrypts it for the dongle in the QR code and sends it over BLE.
    ///
    /// - Parameters:
    ///   - text: The username or password to send.
    ///   - field: Which field is being sent.
    ///   - qrCode: The scanned dongle QR code.
    /// - Returns: The status the dongle reported.
    /// - Throws: A `DongleSendError` if the text can't be sent or the send failed.
    ///
    func send(text: String, field: DongleField, to qrCode: DongleQRCode) async throws -> DongleStatus
}

// MARK: - DefaultDongleSendService

/// The default implementation of `DongleSendService`.
///
final class DefaultDongleSendService: DongleSendService {
    // MARK: Private Properties

    /// Generates a fresh nonce for every message.
    private let nonceGenerator: () -> Data

    /// Provides the current time for the message's `ts` field.
    private let timeProvider: TimeProvider

    /// Delivers the encrypted message over BLE.
    private let transport: DongleBLETransport

    // MARK: Initialization

    /// Creates a new `DefaultDongleSendService`.
    ///
    /// - Parameters:
    ///   - nonceGenerator: Generates a fresh 12-byte nonce from a secure RNG.
    ///   - timeProvider: Provides the current time.
    ///   - transport: Delivers the encrypted message over BLE.
    ///
    init(
        nonceGenerator: @escaping () -> Data = DefaultDongleSendService.randomNonce,
        timeProvider: TimeProvider,
        transport: DongleBLETransport = DefaultDongleBLETransport(),
    ) {
        self.nonceGenerator = nonceGenerator
        self.timeProvider = timeProvider
        self.transport = transport
    }

    // MARK: Type Methods

    /// Returns 12 random bytes from the system's secure random number generator.
    ///
    static func randomNonce() -> Data {
        var bytes = [UInt8](repeating: 0, count: DongleProtocol.nonceLengthBytes)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "Unable to generate a random nonce")
        return Data(bytes)
    }

    // MARK: Methods

    func send(text: String, field: DongleField, to qrCode: DongleQRCode) async throws -> DongleStatus {
        if let error = DongleMessageCodec.validate(text: text) {
            throw error
        }
        var plaintext = DongleMessageCodec.buildPlaintext(
            field: field,
            text: text,
            timestamp: Int64(timeProvider.presentTime.timeIntervalSince1970),
        )
        defer { plaintext.resetBytes(in: 0 ..< plaintext.count) }

        let message = try DongleMessageCodec.encrypt(
            plaintext: plaintext,
            qrCode: qrCode,
            nonce: nonceGenerator(),
        )
        guard DongleMessageCodec.messageLengthRange.contains(message.count) else {
            throw DongleSendError.textTooLong
        }
        return try await transport.send(advertisedName: qrCode.advertisedName, message: message)
    }
}
