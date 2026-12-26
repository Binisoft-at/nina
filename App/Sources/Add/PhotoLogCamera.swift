#if os(iOS)
import SwiftUI
import UIKit
import PhotosUI
import BinisoftKit
import NinaCore

// Round 10, the food camera's screen (iPhone, iPad): the back camera's live picture
// (`BarcodeCapture.food`, a plain preview layer – on screen at once over a quiet placeholder, no
// spinner), a small note while a code that isn't for food is in view, the shutter, and the Photos
// picker beside it. A product's code seen live stops the camera and opens the "No AI needed" card
// at once, a Nina link its card (opened only with a tap there; the sheet decides:
// `PhotoLiveCodes`). The demo screens show a drawn sample meal instead of the live feed.

struct PhotoLogCameraView: View {
    let capture: BarcodeCapture?
    let isRunning: Bool
    let access: BarcodeCameraAccess
    /// The camera didn't start (the Photos button still works).
    var failed = false
    /// The note of a code in view that isn't for food.
    let hint: FoodCode?
    /// Instead of the live feed (the demo screens).
    let sample: CGImage?
    let isTaking: Bool
    /// The line over the shutter: anything, or the label a barcode nobody knew is waiting for.
    var prompt: String = PhotoLogFlow.cameraHint
    @Binding var pickerItem: PhotosPickerItem?
    let onShutter: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // Under the navigation bar the sheet's page colour (`ninaListSurface` in PhotoLogSheet):
            // the title stays readable (the bar has no fill of its own on iOS 26). The picture
            // reaches the sheet's bottom edge; the controls stay above the home indicator.
            Color.black
                .ignoresSafeArea(edges: .bottom)
            picture
            VStack(spacing: NinaSpace.m) {
                if let hint {
                    hintView(hint)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                controls
            }
            .padding(NinaSpace.l)
            .animation(reduceMotion ? nil : NinaMotion.calm, value: hint)
        }
    }

    // MARK: The picture

    @ViewBuilder
    private var picture: some View {
        if let sample {
            Image(decorative: sample, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .ignoresSafeArea(edges: .bottom)
                .accessibilityLabel("Camera")
        } else if access == .denied {
            denied
        } else {
            // Attached at once, before the camera runs: the placeholder shows until the first
            // frame covers it.
            BarcodeCameraWaiting()
            if access == .granted, let capture {
                BarcodeCameraPreview(capture: capture)
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityLabel("Camera")
            }
            if failed {
                BarcodeCameraProblem(text: "The camera couldn't start – choose a photo instead.")
            }
        }
    }

    private var denied: some View {
        VStack(spacing: NinaSpace.s) {
            Text("Allow camera access in Settings to take a photo – or choose one from your photos.")
                .font(.callout)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(.callout.weight(.semibold))
        }
        .padding()
        .background(.thinMaterial, in: .rect(cornerRadius: NinaRadius.inner))
        .padding()
    }

    private func hintView(_ code: FoodCode) -> some View {
        VStack(spacing: NinaSpace.xxs) {
            Text(code.liveHint)
                .font(NinaFont.label)
            if let detail = code.detail {
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.s)
        .background(.regularMaterial, in: .capsule)
        .cameraChrome()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: NinaSpace.m) {
            Text(prompt)
                .font(NinaFont.note)
                .multilineTextAlignment(.center)
                .padding(.horizontal, NinaSpace.m)
                .padding(.vertical, NinaSpace.xs)
                .background(.regularMaterial, in: .capsule)
                .cameraChrome()
            HStack(alignment: .center) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    // Only the button's face: the Photos picker it opens keeps the app's look.
                    Image(systemName: "photo.on.rectangle")
                        .font(.title3.weight(.semibold))
                        .frame(width: 52, height: 52)
                        .background(.regularMaterial, in: .circle)
                        .cameraChrome()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose a Photo")
                Spacer(minLength: NinaSpace.l)
                shutter
                Spacer(minLength: NinaSpace.l)
                // Keeps the shutter in the middle.
                Color.clear.frame(width: 52, height: 52)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: 360)
        }
    }

    private var shutter: some View {
        Button(action: onShutter) {
            ZStack {
                Circle()
                    .strokeBorder(.white, lineWidth: 4)
                    .frame(width: 76, height: 76)
                Circle()
                    .fill(.white)
                    .frame(width: 62, height: 62)
                if isTaking {
                    ProgressView()
                        .tint(.black)
                }
            }
            // A soft dark edge, so the white shutter still shows on a bright scene (a white plate,
            // a label, white packaging).
            .shadow(color: Color.black.opacity(0.3), radius: 3, y: 1)
            .contentShape(Circle())
        }
        .buttonStyle(NinaPressStyle(.icon))
        .disabled(isTaking || (!isRunning && sample == nil))
        .accessibilityLabel("Take Photo")
        .accessibilityHint("Nina reads a barcode or a label on the device; a meal goes to Nina.")
    }
}

private extension View {
    /// The note, the hint and the Photos button are dark in light mode too, as in the system
    /// Camera: a light material vanished on a bright scene (a white plate).
    func cameraChrome() -> some View {
        environment(\.colorScheme, .dark)
    }
}

/// The food camera's session for the sheet: access, running, a still being taken. The sheet's
/// `.task(id: Run)` starts and stops it; `runAgain` starts it again after a card. The camera is the
/// app's one food camera (`BarcodeCapture.food`: set up once, maybe started already while the
/// sheet slid in); the sheet holds it from its first run (`claim`), so a sheet that closes late
/// doesn't stop the next one's.
@MainActor
@Observable
final class PhotoLogCameraModel {
    struct Run: Equatable {
        let wanted: Bool
        let id: UUID
    }

    /// The food camera; nil without one.
    var capture: BarcodeCapture? { BarcodeCamera.isAvailable ? BarcodeCapture.food : nil }
    private(set) var isRunning = false
    /// The camera didn't start (another app is using it, it can't be used right now).
    private(set) var failed = false
    private(set) var access = BarcodeCameraAccess.current
    private(set) var isTaking = false
    /// A new value starts the camera again (back from a card).
    private(set) var runID = UUID()
    /// This sheet's hold on the camera, from its first run (never in `init`: SwiftUI may make a
    /// model it then throws away).
    @ObservationIgnored private var owner: Int?

    /// Asks for the camera the first time, then starts it (or stops it when it isn't wanted).
    /// `onCodes`: the steady codes of the frames that have any.
    func run(_ wanted: Bool, onCodes: @escaping ([FoodCode]) -> Void) async {
        guard wanted else {
            stop()
            return
        }
        if access == .unknown { access = await BarcodeCameraAccess.ask() }
        guard access == .granted, !Task.isCancelled, let camera = capture else { return }
        let owner = self.owner ?? camera.claim()
        self.owner = owner
        camera.onCodes = onCodes
        let started = await camera.start(for: owner)
        // A newer run (back from a card, the sheet closing) has taken over.
        guard !Task.isCancelled else { return }
        isRunning = started
        failed = !started
        AppLog.info("Food camera: \(started ? "running" : "couldn't start")", category: "barcode")
    }

    func stop() {
        if let owner { capture?.stop(for: owner) }
        isRunning = false
    }

    func runAgain() {
        runID = UUID()
    }

    /// The still (the camera's file data); nil while one is being taken or when it failed.
    func takePhoto() async -> Data? {
        guard !isTaking, isRunning, let capture else { return nil }
        isTaking = true
        defer { isTaking = false }
        return await capture.capturePhoto()
    }
}
#endif
