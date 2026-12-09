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
                DongleCameraPreviewView(session: session) { devicePoint in
                    Task {
                        await store.perform(.focusTapped(devicePoint: devicePoint))
                    }
                }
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
                            instructions
                        }
                }
            }
        }
        .edgesIgnoringSafeArea(.horizontal)
        .accessibilityIdentifier("DongleSendScanView")
    }

    /// The camera toggle and the instructions, under the viewfinder.
    private var instructions: some View {
        VStack(spacing: 16) {
            if store.state.isCloseUpAvailable {
                lensPicker
            }
            Text(Localizations.pointYourCameraAtTheQRCodeOnYourDongle)
                .styleGuide(.body)
            Text(store.state.cameraHint)
                .styleGuide(.subheadline)
        }
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...maxDynamicTypeSize)
        .foregroundColor(SharedAsset.Colors.textPrimary.swiftUIColor)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 36)
    }

    /// The toggle between the close-up and normal cameras.
    private var lensPicker: some View {
        Picker(
            Localizations.camera,
            selection: Binding(
                get: { store.state.lens },
                set: { lens in
                    Task {
                        await store.perform(.lensSelected(lens))
                    }
                },
            ),
        ) {
            Text(Localizations.dongleCameraCloseUp)
                .tag(DongleCameraLens.closeUp)
                .accessibilityIdentifier("DongleCameraCloseUpButton")
            Text(Localizations.dongleCameraNormal)
                .tag(DongleCameraLens.normal)
                .accessibilityIdentifier("DongleCameraNormalButton")
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 280)
        .accessibilityIdentifier("DongleCameraLensPicker")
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
