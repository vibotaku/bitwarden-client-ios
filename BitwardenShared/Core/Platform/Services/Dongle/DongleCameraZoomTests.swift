import XCTest

@testable import BitwardenShared

// MARK: - DongleCameraZoomTests

class DongleCameraZoomTests: BitwardenTestCase {
    // MARK: Tests

    /// `minimumSubjectDistance` is the filled code size over the tangent of half the field of view.
    func test_minimumSubjectDistance() {
        // A 90° field of view has tan(45°) = 1, so the distance is the filled code size.
        let distance = DongleCameraZoom.minimumSubjectDistance(
            fieldOfViewDegrees: 90,
            codeSize: 9,
            fillFraction: 0.5,
        )
        XCTAssertEqual(distance, 18, accuracy: 0.001)
    }

    /// `recommendedZoomFactor` zooms in by the ratio of the minimum focus distance to the subject
    /// distance when the camera can't focus close enough.
    func test_recommendedZoomFactor_zoomsIn() {
        // The subject distance is 18 mm, and the camera focuses from 36 mm.
        let zoom = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: 36,
            fieldOfViewDegrees: 90,
            fillFraction: 0.5,
            minimumZoomFactor: 1,
            maximumZoomFactor: 10,
        )
        XCTAssertEqual(zoom, 2, accuracy: 0.001)
    }

    /// `recommendedZoomFactor` doesn't zoom when the camera can focus closer than the subject
    /// distance.
    func test_recommendedZoomFactor_closeFocus() {
        let zoom = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: 10,
            fieldOfViewDegrees: 90,
            fillFraction: 0.5,
            minimumZoomFactor: 1,
            maximumZoomFactor: 10,
        )
        XCTAssertEqual(zoom, 1)
    }

    /// `recommendedZoomFactor` never goes below the minimum zoom factor, such as the wide camera's
    /// zoom on a multi-lens camera.
    func test_recommendedZoomFactor_minimumZoomFactor() {
        let zoom = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: 36,
            fieldOfViewDegrees: 90,
            fillFraction: 0.5,
            minimumZoomFactor: 3,
            maximumZoomFactor: 20,
        )
        XCTAssertEqual(zoom, 3)
    }

    /// `recommendedZoomFactor` is capped by the camera's maximum zoom and by the largest initial
    /// zoom relative to the lens.
    func test_recommendedZoomFactor_capped() {
        let cappedByDevice = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: 360,
            fieldOfViewDegrees: 90,
            fillFraction: 0.5,
            minimumZoomFactor: 1,
            maximumZoomFactor: 3,
        )
        XCTAssertEqual(cappedByDevice, 3)

        let cappedByRelativeZoom = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: 360,
            fieldOfViewDegrees: 90,
            fillFraction: 0.5,
            minimumZoomFactor: 2,
            maximumZoomFactor: 100,
        )
        XCTAssertEqual(cappedByRelativeZoom, 2 * DongleCameraZoom.maxRelativeZoomFactor)
    }

    /// `recommendedZoomFactor` uses the minimum zoom factor when the focus distance or the field of
    /// view is unknown.
    func test_recommendedZoomFactor_unknownValues() {
        XCTAssertEqual(
            DongleCameraZoom.recommendedZoomFactor(
                minimumFocusDistance: -1,
                fieldOfViewDegrees: 90,
                fillFraction: 0.5,
                minimumZoomFactor: 2,
                maximumZoomFactor: 10,
            ),
            2,
        )
        XCTAssertEqual(
            DongleCameraZoom.recommendedZoomFactor(
                minimumFocusDistance: 36,
                fieldOfViewDegrees: 0,
                fillFraction: 0.5,
                minimumZoomFactor: 1,
                maximumZoomFactor: 10,
            ),
            1,
        )
    }

    /// For the dongle's 9 mm code on an ultra-wide camera (about 106°) that focuses from 20 mm,
    /// the code fills the frame from the focus distance at a small zoom.
    func test_recommendedZoomFactor_dongleOnUltraWide() {
        let zoom = DongleCameraZoom.recommendedZoomFactor(
            minimumFocusDistance: 20,
            fieldOfViewDegrees: 106,
            fillFraction: 0.5625,
            minimumZoomFactor: 1,
            maximumZoomFactor: 100,
        )
        XCTAssertGreaterThan(zoom, 1)
        XCTAssertLessThan(zoom, 2)
    }
}
