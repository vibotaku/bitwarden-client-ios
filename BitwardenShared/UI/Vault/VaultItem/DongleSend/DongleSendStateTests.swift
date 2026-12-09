import BitwardenResources
import CoreGraphics
import XCTest

@testable import BitwardenShared

// MARK: - DongleSendStateTests

final class DongleSendStateTests: BitwardenTestCase {
    /// `navigationTitle` matches the field.
    @MainActor
    func test_state_navigationTitle() {
        let usernameState = DongleSendState(cipherId: "1", field: .username)
        let passwordState = DongleSendState(cipherId: "1", field: .password)
        XCTAssertEqual(usernameState.navigationTitle, Localizations.sendUsernameToDongle)
        XCTAssertEqual(passwordState.navigationTitle, Localizations.sendPasswordToDongle)
    }

    /// `cameraHint` suggests the close-up camera only when the device has one.
    func test_state_cameraHint() {
        var state = DongleSendState(cipherId: "1", field: .password)
        XCTAssertEqual(state.cameraHint, Localizations.tapToFocus)
        state.isCloseUpAvailable = true
        XCTAssertEqual(state.cameraHint, Localizations.tapToFocusTryCloseUpIfTheCodeLooksBlurry)
    }
}
