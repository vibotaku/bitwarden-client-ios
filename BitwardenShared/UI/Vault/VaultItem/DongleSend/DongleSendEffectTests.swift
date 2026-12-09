import CoreGraphics
import XCTest

@testable import BitwardenShared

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

    /// The descriptions of the camera effects.
    func test_description_cameraEffects() {
        XCTAssertEqual(DongleSendEffect.lensSelected(.closeUp).description, "lensSelected(closeUp)")
        XCTAssertEqual(
            DongleSendEffect.focusTapped(devicePoint: CGPoint(x: 0.5, y: 0.5)).description,
            "focusTapped((0.5, 0.5))",
        )
    }
}
