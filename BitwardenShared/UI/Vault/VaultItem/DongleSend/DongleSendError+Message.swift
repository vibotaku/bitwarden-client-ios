import BitwardenResources

extension DongleSendError {
    /// The message shown to the user for this error.
    var localizedMessage: String {
        switch self {
        case .emptyText: Localizations.thisFieldIsEmptySoThereIsNothingToSend
        case .dongleTooLong, .textTooLong: Localizations.theDongleCanTypeAtMost256Characters
        case .dongleCharset, .unsupportedCharacters: Localizations.theDongleCanOnlyTypePrintableUSASCIICharacters
        case .bluetoothUnavailable: Localizations.thisDeviceDoesNotSupportBluetoothLowEnergy
        case .bluetoothDisabled: Localizations.bluetoothIsOffTurnItOnAndTryAgain
        case .bluetoothPermissionDenied: Localizations.toSendToYourDongleWeNeedBluetoothAccess
        case .dongleNotFound: Localizations.couldNotFindTheDongle
        case .connectionFailed: Localizations.couldNotConnectToTheDongle
        case .timeout: Localizations.theDongleDidNotRespondInTime
        case .dongleDecryptFailed: Localizations.theDongleCouldNotReadTheMessage
        case .dongleReplay: Localizations.theDongleAlreadyReceivedThisMessage
        case .dongleBusy: Localizations.theDongleIsStillTyping
        case .dongleUnknownStatus: Localizations.theDongleSentAnUnexpectedResponse
        }
    }
}
