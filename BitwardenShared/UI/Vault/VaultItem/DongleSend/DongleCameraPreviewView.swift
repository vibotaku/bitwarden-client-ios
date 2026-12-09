import AVFoundation
import SwiftUI
import UIKit

// MARK: - DongleCameraPreviewView

/// The camera preview of the dongle scan screen. Tapping it reports the tapped point in the
/// camera's coordinates, to focus there.
///
struct DongleCameraPreviewView: UIViewRepresentable {
    // MARK: Types

    /// The view that hosts the preview layer and handles taps.
    final class PreviewView: UIView {
        override static var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        /// Called with the tapped point in the camera's coordinates.
        var onTap: ((CGPoint) -> Void)?

        /// The view's layer, as a preview layer.
        var previewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer // swiftlint:disable:this force_cast
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap)))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// Converts the tap to the camera's coordinates and reports it.
        @objc
        private func handleTap(_ recognizer: UITapGestureRecognizer) {
            let layerPoint = recognizer.location(in: self)
            onTap?(previewLayer.captureDevicePointConverted(fromLayerPoint: layerPoint))
        }
    }

    // MARK: Properties

    /// The capture session shown in the preview.
    let session: AVCaptureSession

    /// Called with the tapped point in the camera's coordinates.
    let onTap: (CGPoint) -> Void

    // MARK: UIViewRepresentable

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onTap = onTap
        view.accessibilityIdentifier = "DongleCameraPreview"
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.onTap = onTap
    }
}
