import AVFoundation
import BitwardenKit
import BitwardenKitMocks
import BitwardenResources
import BitwardenSdk
import TestHelpers
import XCTest

@testable import BitwardenShared
@testable import BitwardenSharedMocks

// MARK: - DongleSendProcessorTests

final class DongleSendProcessorTests: BitwardenTestCase { // swiftlint:disable:this type_body_length
    // MARK: Properties

    var cameraService: MockCameraService!
    var coordinator: MockCoordinator<VaultItemRoute, VaultItemEvent>!
    var delegate: MockDongleSendDelegate!
    var dongleSendService: MockDongleSendService!
    var errorReporter: MockErrorReporter!
    var subject: DongleSendProcessor!
    var vaultRepository: MockVaultRepository!

    /// A valid dongle QR code.
    let validQRCode = "BWD1:4F2E91:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"

    // MARK: Setup & Teardown

    override func setUp() {
        super.setUp()

        cameraService = MockCameraService()
        coordinator = MockCoordinator()
        delegate = MockDongleSendDelegate()
        dongleSendService = MockDongleSendService()
        errorReporter = MockErrorReporter()
        vaultRepository = MockVaultRepository()
        vaultRepository.fetchCipherResult = .success(.loginFixture(
            id: "1",
            login: .fixture(password: "hunter2", username: "user@example.com"),
        ))
        dongleSendService.sendReturnValue = .ok

        subject = makeSubject(field: .password)
    }

    override func tearDown() {
        super.tearDown()
        cameraService = nil
        coordinator = nil
        delegate = nil
        dongleSendService = nil
        errorReporter = nil
        subject = nil
        vaultRepository = nil
    }

    // MARK: Helpers

    @MainActor
    private func makeSubject(field: DongleField) -> DongleSendProcessor {
        DongleSendProcessor(
            coordinator: coordinator.asAnyCoordinator(),
            delegate: delegate,
            services: ServiceContainer.withMocks(
                cameraService: cameraService,
                dongleSendService: dongleSendService,
                errorReporter: errorReporter,
                vaultRepository: vaultRepository,
            ),
            state: DongleSendState(cipherId: "1", field: field),
        )
    }

    /// Scans a code with the given status reported by the dongle, and returns the alert message.
    @MainActor
    private func messageForStatus(_ status: DongleStatus) async throws -> String? {
        dongleSendService.sendReturnValue = status
        await subject.perform(.qrCodeScanned(validQRCode))
        return try XCTUnwrap(coordinator.alertShown.last).message
    }

    // MARK: Tests - Scanning

    /// `perform(_:)` with `.appeared` shows an alert and dismisses if the device has no camera.
    @MainActor
    func test_perform_appeared_noCamera() async throws {
        cameraService.deviceHasCamera = false
        await subject.perform(.appeared)

        let alert = try XCTUnwrap(coordinator.alertShown.last)
        XCTAssertEqual(alert.title, Localizations.couldNotStartTheCamera)
        coordinator.alertOnDismissed?()
        XCTAssertEqual(coordinator.routes, [.dismiss()])
        XCTAssertFalse(cameraService.didStart)
    }

    /// `perform(_:)` with `.appeared` asks to open settings if camera access was denied.
    @MainActor
    func test_perform_appeared_cameraDenied() async throws {
        cameraService.cameraAuthorizationStatus = .denied
        await subject.perform(.appeared)

        let alert = try XCTUnwrap(coordinator.alertShown.last)
        XCTAssertEqual(alert.title, Localizations.allowCameraAccess)
        try await alert.tapAction(title: Localizations.goToSettings)
        XCTAssertEqual(subject.state.url, URL(string: UIApplication.openSettingsURLString))
        XCTAssertEqual(coordinator.routes.last, .dismiss())
    }

    /// `perform(_:)` with `.appeared` starts the camera and sends the scanned code.
    @MainActor
    func test_perform_appeared_scanSends() {
        let publisher = MockCameraService.ScanPublisher(nil)
        cameraService.cameraAuthorizationStatus = .authorized
        cameraService.startResult = .success(AVCaptureSession())
        cameraService.resultsPublisher = publisher
        let task = Task {
            await subject.perform(.appeared)
        }
        waitFor(subject.state.cameraSession != nil)
        publisher.send(ScanResult(content: validQRCode, codeType: .qr))
        waitFor(!coordinator.routes.isEmpty)
        task.cancel()

        XCTAssertTrue(cameraService.didStart)
        XCTAssertEqual(dongleSendService.sendReceivedArguments?.text, "hunter2")
        XCTAssertEqual(dongleSendService.sendReceivedArguments?.field, .password)
        XCTAssertEqual(dongleSendService.sendReceivedArguments?.qrCode.dongleId, "4F2E91")
    }

    /// `perform(_:)` with `.appeared` logs and closes if the camera fails to start.
    @MainActor
    func test_perform_appeared_cameraStartFails() async throws {
        cameraService.cameraAuthorizationStatus = .authorized
        cameraService.startResult = .failure(CameraServiceError.unableToStartCaptureSession)
        await subject.perform(.appeared)

        XCTAssertEqual(errorReporter.errors as? [CameraServiceError], [.unableToStartCaptureSession])
        XCTAssertEqual(coordinator.alertShown.last?.title, Localizations.couldNotStartTheCamera)
    }

    /// `perform(_:)` with `.disappeared` stops the camera.
    @MainActor
    func test_perform_disappeared() async {
        await subject.perform(.disappeared)
        XCTAssertTrue(cameraService.didStop)
    }

    /// `perform(_:)` with `.qrCodeScanned` rejects codes that aren't dongle codes, without reading
    /// the vault or using Bluetooth, and resumes scanning once the alert is dismissed.
    @MainActor
    func test_perform_qrCodeScanned_notADongleCode() async throws {
        await subject.perform(.qrCodeScanned("otpauth://totp/Example?secret=JBSWY3DPEHPK3PXP"))

        let alert = try XCTUnwrap(coordinator.alertShown.last)
        XCTAssertEqual(alert.message, Localizations.thisIsNotADongleQRCode)
        XCTAssertNil(vaultRepository.fetchCipherId)
        XCTAssertFalse(dongleSendService.sendCalled)
        XCTAssertTrue(subject.isHandlingScan)

        // Further scans are ignored while the alert shows.
        await subject.perform(.qrCodeScanned(validQRCode))
        XCTAssertFalse(dongleSendService.sendCalled)

        try await alert.tapAction(title: Localizations.ok)
        XCTAssertFalse(subject.isHandlingScan)
        await subject.perform(.qrCodeScanned(validQRCode))
        XCTAssertTrue(dongleSendService.sendCalled)
    }

    // MARK: Tests - Statuses

    /// `perform(_:)` with `.qrCodeScanned` sends the password and, on `OK`, dismisses and tells the
    /// delegate so it can show "Password sent".
    @MainActor
    func test_perform_qrCodeScanned_ok_password() async throws {
        await subject.perform(.qrCodeScanned(validQRCode))

        XCTAssertEqual(vaultRepository.fetchCipherId, "1")
        XCTAssertEqual(dongleSendService.sendReceivedArguments?.text, "hunter2")
        XCTAssertEqual(dongleSendService.sendReceivedArguments?.field, .password)
        XCTAssertEqual(coordinator.loadingOverlaysShown, [LoadingOverlayState(title: Localizations.sendingToDongle)])
        XCTAssertFalse(coordinator.isLoadingOverlayShowing)
        XCTAssertTrue(coordinator.alertShown.isEmpty)

        guard case let .dismiss(dismissAction) = try XCTUnwrap(coordinator.routes.last) else {
            return XCTFail("Expected a dismiss route")
        }
        dismissAction?.action()
        XCTAssertEqual(delegate.completedFields, [.password])
        XCTAssertEqual(DongleField.password.sentMessage, Localizations.passwordSent)
    }

    /// `perform(_:)` with `.qrCodeScanned` sends the username and, on `OK`, reports "Username sent".
    @MainActor
    func test_perform_qrCodeScanned_ok_username() async throws {
        subject = makeSubject(field: .username)
        await subject.perform(.qrCodeScanned(validQRCode))

        XCTAssertEqual(dongleSendService.sendReceivedArguments?.text, "user@example.com")
        XCTAssertEqual(dongleSendService.sendReceivedArguments?.field, .username)
        guard case let .dismiss(dismissAction) = try XCTUnwrap(coordinator.routes.last) else {
            return XCTFail("Expected a dismiss route")
        }
        dismissAction?.action()
        XCTAssertEqual(delegate.completedFields, [.username])
        XCTAssertEqual(DongleField.username.sentMessage, Localizations.usernameSent)
    }

    /// `perform(_:)` with `.qrCodeScanned` shows the message for `ERR_DECRYPT`.
    @MainActor
    func test_perform_qrCodeScanned_errDecrypt() async throws {
        let message = try await messageForStatus(.errDecrypt)
        XCTAssertEqual(message, Localizations.theDongleCouldNotReadTheMessage)
        XCTAssertTrue(coordinator.routes.isEmpty)
        XCTAssertTrue(delegate.completedFields.isEmpty)
    }

    /// `perform(_:)` with `.qrCodeScanned` shows the message for `ERR_REPLAY`.
    @MainActor
    func test_perform_qrCodeScanned_errReplay() async throws {
        let message = try await messageForStatus(.errReplay)
        XCTAssertEqual(message, Localizations.theDongleAlreadyReceivedThisMessage)
        XCTAssertTrue(coordinator.routes.isEmpty)
    }

    /// `perform(_:)` with `.qrCodeScanned` shows the message for `ERR_TOO_LONG`.
    @MainActor
    func test_perform_qrCodeScanned_errTooLong() async throws {
        let message = try await messageForStatus(.errTooLong)
        XCTAssertEqual(message, Localizations.theDongleCanTypeAtMost256Characters)
        XCTAssertTrue(coordinator.routes.isEmpty)
    }

    /// `perform(_:)` with `.qrCodeScanned` shows the message for `ERR_CHARSET`.
    @MainActor
    func test_perform_qrCodeScanned_errCharset() async throws {
        let message = try await messageForStatus(.errCharset)
        XCTAssertEqual(message, Localizations.theDongleCanOnlyTypePrintableUSASCIICharacters)
        XCTAssertTrue(coordinator.routes.isEmpty)
    }

    /// `perform(_:)` with `.qrCodeScanned` shows the message for `BUSY`.
    @MainActor
    func test_perform_qrCodeScanned_busy() async throws {
        let message = try await messageForStatus(.busy)
        XCTAssertEqual(message, Localizations.theDongleIsStillTyping)
        XCTAssertTrue(coordinator.routes.isEmpty)
    }

    // MARK: Tests - Errors

    /// `perform(_:)` with `.qrCodeScanned` shows each transport error's message.
    @MainActor
    func test_perform_qrCodeScanned_transportErrors() async throws {
        let cases: [(DongleSendError, String)] = [
            (.bluetoothUnavailable, Localizations.thisDeviceDoesNotSupportBluetoothLowEnergy),
            (.bluetoothDisabled, Localizations.bluetoothIsOffTurnItOnAndTryAgain),
            (.dongleNotFound, Localizations.couldNotFindTheDongle),
            (.connectionFailed, Localizations.couldNotConnectToTheDongle),
            (.timeout, Localizations.theDongleDidNotRespondInTime),
            (.dongleUnknownStatus, Localizations.theDongleSentAnUnexpectedResponse),
            (.textTooLong, Localizations.theDongleCanTypeAtMost256Characters),
            (.unsupportedCharacters, Localizations.theDongleCanOnlyTypePrintableUSASCIICharacters),
        ]
        for (error, expectedMessage) in cases {
            dongleSendService.sendThrowableError = error
            await subject.perform(.qrCodeScanned(validQRCode))
            let alert = try XCTUnwrap(coordinator.alertShown.last)
            XCTAssertEqual(alert.message, expectedMessage, "\(error)")
            try await alert.tapAction(title: Localizations.ok)
        }
        XCTAssertTrue(coordinator.routes.isEmpty)
        XCTAssertTrue(errorReporter.errors.isEmpty)
    }

    /// `perform(_:)` with `.qrCodeScanned` offers to open settings if Bluetooth access was denied,
    /// and keeps the screen open.
    @MainActor
    func test_perform_qrCodeScanned_bluetoothPermissionDenied() async throws {
        dongleSendService.sendThrowableError = DongleSendError.bluetoothPermissionDenied
        await subject.perform(.qrCodeScanned(validQRCode))

        let alert = try XCTUnwrap(coordinator.alertShown.last)
        XCTAssertEqual(alert.title, Localizations.allowBluetoothAccess)
        XCTAssertEqual(alert.message, Localizations.toSendToYourDongleWeNeedBluetoothAccess)
        try await alert.tapAction(title: Localizations.goToSettings)
        XCTAssertEqual(subject.state.url, URL(string: UIApplication.openSettingsURLString))
        XCTAssertTrue(coordinator.routes.isEmpty)
        XCTAssertFalse(subject.isHandlingScan)
    }

    /// `perform(_:)` with `.qrCodeScanned` doesn't send an empty field.
    @MainActor
    func test_perform_qrCodeScanned_emptyField() async throws {
        vaultRepository.fetchCipherResult = .success(.loginFixture(id: "1", login: .fixture(password: nil)))
        await subject.perform(.qrCodeScanned(validQRCode))

        XCTAssertFalse(dongleSendService.sendCalled)
        XCTAssertEqual(coordinator.alertShown.last?.message, Localizations.thisFieldIsEmptySoThereIsNothingToSend)
    }

    /// `perform(_:)` with `.qrCodeScanned` doesn't send a password the user can't view.
    @MainActor
    func test_perform_qrCodeScanned_hiddenPassword() async throws {
        vaultRepository.fetchCipherResult = .success(.loginFixture(
            id: "1",
            login: .fixture(password: "hunter2"),
            viewPassword: false,
        ))
        await subject.perform(.qrCodeScanned(validQRCode))

        XCTAssertFalse(dongleSendService.sendCalled)
        XCTAssertEqual(coordinator.alertShown.last?.message, Localizations.thisFieldIsEmptySoThereIsNothingToSend)
    }

    /// `perform(_:)` with `.qrCodeScanned` logs vault errors and shows a generic error.
    @MainActor
    func test_perform_qrCodeScanned_vaultError() async throws {
        vaultRepository.fetchCipherResult = .failure(BitwardenTestError.example)
        await subject.perform(.qrCodeScanned(validQRCode))

        XCTAssertFalse(dongleSendService.sendCalled)
        XCTAssertEqual(errorReporter.errors as? [BitwardenTestError], [.example])
        XCTAssertEqual(coordinator.alertShown.last?.message, Localizations.genericErrorMessage)
    }

    // MARK: Tests - Actions

    /// `receive(_:)` with `.dismissPressed` dismisses the screen.
    @MainActor
    func test_receive_dismissPressed() {
        subject.receive(.dismissPressed)
        XCTAssertEqual(coordinator.routes, [.dismiss()])
    }

    /// `receive(_:)` with `.clearURL` clears the URL.
    @MainActor
    func test_receive_clearURL() {
        subject.state.url = URL(string: "https://example.com")
        subject.receive(.clearURL)
        XCTAssertNil(subject.state.url)
    }

    /// `navigationTitle` matches the field.
    @MainActor
    func test_state_navigationTitle() {
        let usernameState = DongleSendState(cipherId: "1", field: .username)
        let passwordState = DongleSendState(cipherId: "1", field: .password)
        XCTAssertEqual(usernameState.navigationTitle, Localizations.sendUsernameToDongle)
        XCTAssertEqual(passwordState.navigationTitle, Localizations.sendPasswordToDongle)
    }
}

// MARK: - MockDongleSendDelegate

@MainActor
class MockDongleSendDelegate: DongleSendDelegate {
    var completedFields = [DongleField]()

    func dongleSendCompleted(field: DongleField) {
        completedFields.append(field)
    }
}

// MARK: - DongleSendEffectTests

final class DongleSendEffectTests: BitwardenTestCase {
    /// The description of a scanned QR code effect never includes the QR code, which holds the key.
    func test_description_redactsQRCode() {
        let content = "BWD1:A1B2C3:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8"
        let effect = DongleSendEffect.qrCodeScanned(content)
        XCTAssertFalse(String(describing: effect).contains("AAECAw"))
        XCTAssertFalse(String(reflecting: effect).contains("AAECAw"))
        XCTAssertEqual(effect.description, "qrCodeScanned(<redacted>)")
    }
}
