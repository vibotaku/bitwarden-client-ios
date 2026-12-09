import BitwardenKit
import BitwardenResources
@preconcurrency import BitwardenSdk
import UIKit

// MARK: - DongleSendProcessor

/// A processor for the screen that scans a T-Dongle-S3's QR code and sends a login field to it.
///
/// The credential is only read from the vault after the user scanned a valid dongle QR code. The
/// credential and the dongle's key are never stored in the state and never logged.
///
final class DongleSendProcessor: StateProcessor<DongleSendState, DongleSendAction, DongleSendEffect> {
    // MARK: Types

    typealias Services = HasCameraService
        & HasDongleCameraService
        & HasDongleSendService
        & HasErrorReporter
        & HasVaultRepository

    // MARK: Private Properties

    /// The `Coordinator` that handles navigation.
    private let coordinator: AnyCoordinator<VaultItemRoute, VaultItemEvent>

    /// The delegate notified after a successful send.
    private let delegate: DongleSendDelegate?

    /// Whether a scanned code is being handled, or its error is still showing. Further scans are
    /// ignored until it's done, so one QR code isn't sent twice.
    private(set) var isHandlingScan = false

    /// The services used by this processor.
    private let services: Services

    // MARK: Initialization

    /// Creates a new `DongleSendProcessor`.
    ///
    /// - Parameters:
    ///   - coordinator: The `Coordinator` that handles navigation.
    ///   - delegate: The delegate notified after a successful send. It's held strongly, since it
    ///     may be a small object that only exists for this send.
    ///   - services: The services used by this processor.
    ///   - state: The initial state of the processor.
    ///
    init(
        coordinator: AnyCoordinator<VaultItemRoute, VaultItemEvent>,
        delegate: DongleSendDelegate?,
        services: Services,
        state: DongleSendState,
    ) {
        self.coordinator = coordinator
        self.delegate = delegate
        self.services = services
        super.init(state: state)
    }

    // MARK: Methods

    override func perform(_ effect: DongleSendEffect) async {
        switch effect {
        case .appeared:
            await startScanning()
        case .disappeared:
            services.dongleCameraService.stopCameraSession()
        case let .focusTapped(devicePoint):
            services.dongleCameraService.focus(at: devicePoint)
        case let .lensSelected(lens):
            await selectLens(lens)
        case let .qrCodeScanned(content):
            await handleScannedCode(content)
        }
    }

    override func receive(_ action: DongleSendAction) {
        switch action {
        case .clearURL:
            state.url = nil
        case .dismissPressed:
            coordinator.navigate(to: .dismiss())
        }
    }

    // MARK: Private Methods

    /// Starts the camera and handles the scanned QR codes until the screen goes away.
    ///
    private func startScanning() async {
        guard services.cameraService.deviceSupportsCamera() else {
            showAlertAndDismiss(.defaultAlert(title: Localizations.couldNotStartTheCamera))
            return
        }
        guard await services.cameraService.checkStatusOrRequestCameraAuthorization() == .authorized else {
            showSettingsAlert(
                title: Localizations.allowCameraAccess,
                message: Localizations.toScanYourDongleQRCodeWeNeedAccessToYourCamera,
                dismissesScreen: true,
            )
            return
        }
        state.isCloseUpAvailable = services.dongleCameraService.isCloseUpAvailable()
        do {
            state.cameraSession = try await services.dongleCameraService.startCameraSession(lens: state.lens)
        } catch {
            services.errorReporter.log(error: error)
            showAlertAndDismiss(.defaultAlert(title: Localizations.couldNotStartTheCamera))
            return
        }

        for await result in services.dongleCameraService.getScanResultPublisher() {
            guard let result else { continue }
            await handleScannedCode(result.content)
        }
    }

    /// Switches the camera to the close-up or normal lens. If switching fails, the current camera
    /// keeps running.
    ///
    /// - Parameter lens: The lens to switch to.
    ///
    private func selectLens(_ lens: DongleCameraLens) async {
        guard lens != state.lens, state.cameraSession != nil else { return }
        guard lens == .normal || state.isCloseUpAvailable else { return }
        do {
            try await services.dongleCameraService.switchLens(to: lens)
            state.lens = lens
        } catch {
            services.errorReporter.log(error: error)
        }
    }

    /// Handles a scanned QR code: parses it, reads the field from the vault and sends it.
    ///
    /// - Parameter content: The text of the QR code.
    ///
    private func handleScannedCode(_ content: String) async {
        guard !isHandlingScan else { return }
        isHandlingScan = true

        guard let qrCode = DongleQRCode(content: content) else {
            showError(message: Localizations.thisIsNotADongleQRCode)
            return
        }

        coordinator.showLoadingOverlay(LoadingOverlayState(title: Localizations.sendingToDongle))
        let result: Result<DongleStatus, Error>
        do {
            let text = try await fieldText()
            result = try await .success(services.dongleSendService.send(text: text, field: state.field, to: qrCode))
        } catch {
            result = .failure(error)
        }
        coordinator.hideLoadingOverlay()
        handleResult(result)
    }

    /// Reads the field to send from the vault.
    ///
    /// - Returns: The username or password.
    /// - Throws: `DongleSendError.emptyText` if the field is empty or the password can't be viewed.
    ///
    private func fieldText() async throws -> String {
        guard let cipher = try await services.vaultRepository.fetchCipher(withId: state.cipherId) else {
            throw DongleSendError.emptyText
        }
        let text: String? = switch state.field {
        case .username:
            cipher.login?.username
        case .password:
            cipher.viewPassword ? cipher.login?.password : nil
        }
        guard let text, !text.isEmpty else { throw DongleSendError.emptyText }
        return text
    }

    /// Shows the result of a send.
    ///
    /// - Parameter result: The status reported by the dongle, or the error.
    ///
    private func handleResult(_ result: Result<DongleStatus, Error>) {
        switch result {
        case let .success(status):
            if let error = status.sendError {
                showError(message: error.localizedMessage)
            } else {
                let field = state.field
                let delegate = delegate
                coordinator.navigate(to: .dismiss(DismissAction {
                    delegate?.dongleSendCompleted(field: field)
                }))
            }
        case let .failure(error as DongleSendError):
            if error == .bluetoothPermissionDenied {
                showSettingsAlert(
                    title: Localizations.allowBluetoothAccess,
                    message: error.localizedMessage,
                    dismissesScreen: false,
                )
            } else {
                showError(message: error.localizedMessage)
            }
        case let .failure(error):
            // Vault and CryptoKit errors don't contain the credential or the key.
            services.errorReporter.log(error: error)
            showError(message: Localizations.genericErrorMessage)
        }
    }

    /// Shows an error alert. Scanning resumes once it's dismissed.
    ///
    /// - Parameter message: The error message.
    ///
    private func showError(message: String) {
        coordinator.showAlert(.defaultAlert(
            title: Localizations.anErrorHasOccurred,
            message: message,
            alertActions: [
                AlertAction(title: Localizations.ok, style: .cancel) { [weak self] _, _ in
                    self?.isHandlingScan = false
                },
            ],
        ))
    }

    /// Shows an alert and closes the screen once it's dismissed.
    ///
    /// - Parameter alert: The alert to show.
    ///
    private func showAlertAndDismiss(_ alert: Alert) {
        coordinator.showAlert(alert) { [weak self] in
            self?.coordinator.navigate(to: .dismiss())
        }
    }

    /// Shows an alert that offers to open the app's settings, for a missing permission.
    ///
    /// - Parameters:
    ///   - title: The alert's title.
    ///   - message: The alert's message.
    ///   - dismissesScreen: Whether the screen closes after the alert, because it can't work
    ///     without the permission.
    ///
    private func showSettingsAlert(title: String, message: String, dismissesScreen: Bool) {
        let finish: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            if dismissesScreen {
                coordinator.navigate(to: .dismiss())
            } else {
                isHandlingScan = false
            }
        }
        coordinator.showAlert(Alert(
            title: title,
            message: message,
            alertActions: [
                AlertAction(title: Localizations.goToSettings, style: .default) { [weak self] _, _ in
                    self?.state.url = URL(string: UIApplication.openSettingsURLString)
                    finish()
                },
                AlertAction(title: Localizations.notNow, style: .cancel) { _, _ in
                    finish()
                },
            ],
        ))
    }
}
