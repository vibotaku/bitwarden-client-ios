// MARK: - DongleSendAction

/// Actions that can be processed by a `DongleSendProcessor`.
///
enum DongleSendAction: Equatable {
    /// The URL has been opened, so clear it from the state.
    case clearURL

    /// The dismiss button was pressed.
    case dismissPressed
}
