// MARK: - VaultItemManagementMenuAction

/// Actions that can be handled by an `AddEditItemProcessor` and  `ViewItemProcessor`.
enum VaultItemManagementMenuAction: Equatable {
    /// The attachments option was tapped.
    case attachments

    /// The clone option was tapped.
    case clone

    /// The collections option was tapped.
    case editCollections

    /// The move to organization option was tapped.
    case moveToOrganization

    /// The restore option was tapped.
    case restore

    /// The send password option was tapped, which sends the password to a T-Dongle-S3.
    case sendPasswordToDongle

    /// The send username option was tapped, which sends the username to a T-Dongle-S3.
    case sendUsernameToDongle
}
