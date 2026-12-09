import CoreGraphics
import Foundation

// MARK: - DongleCameraZoom

/// Works out the camera zoom that lets the dongle's QR code fill the frame while the phone is no
/// closer than the camera can focus.
///
/// This follows Apple's barcode-scanning guidance (the AVCamBarcode sample): the closest distance
/// at which the code fills the frame comes from the field of view, and if the camera can't focus
/// that close, zooming in by the ratio of the minimum focus distance to that distance lets the
/// user hold the phone at the minimum focus distance instead.
///
enum DongleCameraZoom {
    // MARK: Constants

    /// The width of the QR code on the dongle's screen, in millimeters.
    ///
    /// The 0.96 inch, 80 x 160 pixel LCD has a pixel pitch of about 0.136 mm, and a version 4 QR
    /// code (33 modules) at 2 pixels per module is 66 pixels wide.
    static let qrCodeSizeMillimeters: Float = 9

    /// The largest initial zoom, relative to the lens's own framing. It keeps the preview usable
    /// on cameras that report a far minimum focus distance.
    static let maxRelativeZoomFactor: CGFloat = 4

    // MARK: Methods

    /// The closest distance at which a code of the given size fills the given part of the frame.
    ///
    /// - Parameters:
    ///   - fieldOfViewDegrees: The camera's horizontal field of view, in degrees.
    ///   - codeSize: The width of the code, in millimeters.
    ///   - fillFraction: The part of the frame's width the code should fill, between 0 and 1.
    /// - Returns: The distance in millimeters.
    ///
    static func minimumSubjectDistance(fieldOfViewDegrees: Float, codeSize: Float, fillFraction: Float) -> Float {
        let halfFieldOfView = fieldOfViewDegrees / 2 * .pi / 180
        let filledCodeSize = codeSize / fillFraction
        return filledCodeSize / tan(halfFieldOfView)
    }

    /// The zoom factor to start the camera with.
    ///
    /// - Parameters:
    ///   - minimumFocusDistance: The camera's minimum focus distance in millimeters, or a negative
    ///     value if it's unknown.
    ///   - fieldOfViewDegrees: The camera's horizontal field of view at a zoom factor of 1.
    ///   - fillFraction: The part of the frame's width the code should fill, between 0 and 1.
    ///   - minimumZoomFactor: The smallest zoom factor to use, such as the zoom at which a
    ///     multi-lens camera shows the wide camera.
    ///   - maximumZoomFactor: The largest zoom factor the camera supports.
    ///   - codeSize: The width of the code, in millimeters.
    /// - Returns: The zoom factor, between `minimumZoomFactor` and `maximumZoomFactor`.
    ///
    static func recommendedZoomFactor(
        minimumFocusDistance: Float,
        fieldOfViewDegrees: Float,
        fillFraction: Float,
        minimumZoomFactor: CGFloat,
        maximumZoomFactor: CGFloat,
        codeSize: Float = qrCodeSizeMillimeters,
    ) -> CGFloat {
        let lowerBound = max(1, minimumZoomFactor)
        let upperBound = max(lowerBound, min(maximumZoomFactor, lowerBound * maxRelativeZoomFactor))
        guard minimumFocusDistance > 0, fieldOfViewDegrees > 0, fillFraction > 0 else {
            return lowerBound
        }

        let subjectDistance = minimumSubjectDistance(
            fieldOfViewDegrees: fieldOfViewDegrees,
            codeSize: codeSize,
            fillFraction: fillFraction,
        )
        let zoomFactor = subjectDistance < minimumFocusDistance
            ? CGFloat(minimumFocusDistance / subjectDistance)
            : 1
        return min(max(zoomFactor, lowerBound), upperBound)
    }
}
