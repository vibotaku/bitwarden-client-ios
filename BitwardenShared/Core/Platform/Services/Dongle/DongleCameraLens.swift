// MARK: - DongleCameraLens

/// The back camera used to scan a dongle's QR code.
///
enum DongleCameraLens: Equatable, Sendable {
    /// The ultra-wide camera, which can focus very close (macro). It sees the dongle's small QR
    /// code best from a few centimeters away.
    case closeUp

    /// The wide camera, through the back camera that switches lenses automatically, so iOS can
    /// still move to the ultra-wide camera when the code is too close for the wide one.
    case normal
}
