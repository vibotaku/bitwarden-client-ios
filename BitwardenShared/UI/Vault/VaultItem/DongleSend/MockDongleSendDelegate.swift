@testable import BitwardenShared

// MARK: - MockDongleSendDelegate

@MainActor
class MockDongleSendDelegate: DongleSendDelegate {
    var completedFields = [DongleField]()

    func dongleSendCompleted(field: DongleField) {
        completedFields.append(field)
    }
}
