import AVFoundation
import BitwardenKit
import BitwardenResources
import SwiftUI

// MARK: - DongleSendView

/// A view that shows the camera to scan a T-Dongle-S3's QR code, then sends a login field to it.
///
struct DongleSendView: View {
    // MARK: Properties

    /// The maximum dynamic type size for the view.
    var maxDynamicTypeSize: DynamicTypeSize = .xxLarge

    /// An action that opens URLs.
    @Environment(\.openURL) private var openURL

    /// The `Store` for this view.
    @ObservedObject var store: Store<DongleSendState, DongleSendAction, DongleSendEffect>

    // MARK: Views

    var body: some View {
        content
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(store.state.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                cancelToolbarItem {
                    store.send(.dismissPressed)
                }
            }
            .task {
                await store.perform(.appeared)
            }
            .onDisappear {
                Task {
                    await store.perform(.disappeared)
                }
            }
            .onChange(of: store.state.url) { newValue in
                guard let url = newValue else { return }
                openURL(url)
                store.send(.clearURL)
            }
    }

    private var content: some View {
        ZStack {
            if let session = store.state.cameraSession {
                CameraPreviewView(session: session)
            }
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    Spacer()
                    CornerBorderShape(cornerLength: proxy.size.width * 0.065, lineWidth: 3)
                        .stroke(lineWidth: 3)
                        .foregroundColor(SharedAsset.Colors.iconSecondary.swiftUIColor)
                        .frame(width: proxy.size.width * 0.65, height: proxy.size.width * 0.65)
                        .frame(maxWidth: .infinity)
                    Spacer()
                    Rectangle()
                        .foregroundColor(.black)
                        .opacity(0.5)
                        .frame(height: proxy.size.height / 3)
                        .overlay {
                            Text(Localizations.pointYourCameraAtTheQRCodeOnYourDongle)
                                .styleGuide(.body)
                                .multilineTextAlignment(.center)
                                .dynamicTypeSize(...maxDynamicTypeSize)
                                .foregroundColor(SharedAsset.Colors.textPrimary.swiftUIColor)
                                .environment(\.colorScheme, .dark)
                                .padding(36)
                        }
                }
            }
        }
        .edgesIgnoringSafeArea(.horizontal)
        .accessibilityIdentifier("DongleSendScanView")
    }
}

#if DEBUG
#Preview("Dongle Send View") {
    NavigationView {
        DongleSendView(
            store: Store(
                processor: StateProcessor(
                    state: DongleSendState(cipherId: "1", field: .password),
                ),
            ),
        )
    }
    .navigationViewStyle(.stack)
}
#endif
