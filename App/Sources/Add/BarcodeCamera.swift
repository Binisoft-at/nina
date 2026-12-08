#if os(iOS)
import SwiftUI
import UIKit
import AVFoundation
import NinaCore

// The barcode camera (iPhone, iPad): the back camera's picture with AVFoundation reading the codes
// (EAN-13, EAN-8, UPC-E, ITF-14). The session is set up and run on its own queue, like the progress
// photos' camera; the picture is a plain layer, so nothing of the camera is a view controller inside
// the form's rows. The camera asks for access itself, starts once access is given and stops after
// the first product code, when the sheet closes or the amount page opens. It zooms in a little on
// cameras that can't focus close (`BarcodeScan.zoomFactor`). It replaced VisionKit's scanner (a view
// controller in a form row), with which scanning crashed in 1.5.0.

enum BarcodeCamera {
    /// The device has a back camera (looked up once).
    static let isAvailable: Bool = BarcodeCapture.camera() != nil
}

/// Whether Nina may use the camera.
enum BarcodeCameraAccess: Equatable {
    case unknown, granted, denied

    static var current: BarcodeCameraAccess {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .granted
        case .notDetermined: .unknown
        default: .denied
        }
    }

    /// Asks once (the system's question); afterwards the answer stands.
    static func ask() async -> BarcodeCameraAccess {
        let now = current
        guard now == .unknown else { return now }
        return await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
    }
}

/// Owns the capture session (set up and run on its own queue) and reports the first product code
/// read after each `start` on the main actor.
final class BarcodeCapture: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCaptureMetadataOutput()
    private let queue = DispatchQueue(label: "at.binisoft.nina.barcode.camera")
    /// Set up once (session queue).
    private var isConfigured = false
    /// The first product code since `start`.
    @MainActor var onFound: ((String) -> Void)?
    @MainActor private var hasReported = false

    /// The back camera.
    static func camera() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    /// Starts the camera (set up the first time); false when there is none or it can't be used.
    @MainActor
    func start() async -> Bool {
        hasReported = false
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            queue.async {
                let ready = self.configure()
                if ready, !self.session.isRunning { self.session.startRunning() }
                continuation.resume(returning: ready && self.session.isRunning)
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    // Called on the main queue (`setMetadataObjectsDelegate(_:queue: .main)`).
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        let codes = metadataObjects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
        guard !codes.isEmpty else { return }
        if Thread.isMainThread {
            MainActor.assumeIsolated { self.report(codes) }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { self.report(codes) } }
        }
    }

    @MainActor
    private func report(_ codes: [String]) {
        guard !hasReported, let code = codes.lazy.compactMap({ BarcodeScan.productCode($0) }).first else { return }
        hasReported = true
        stop()
        onFound?(code)
    }

    /// The back camera with the code reader; on the session queue.
    private func configure() -> Bool {
        if isConfigured { return true }
        guard let device = BarcodeCapture.camera(),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            return false
        }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            session.commitConfiguration()
            return false
        }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        // Only types this output offers (another type would raise an exception).
        let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .itf14]
        let offered = output.availableMetadataObjectTypes
        output.metadataObjectTypes = wanted.filter { offered.contains($0) }
        session.commitConfiguration()
        BarcodeCapture.focusClose(device)
        isConfigured = true
        return true
    }

    /// Continuous focus on near things, and a little zoom when the camera can't focus close enough.
    private static func focusClose(_ device: AVCaptureDevice) {
        do { try device.lockForConfiguration() } catch { return }
        defer { device.unlockForConfiguration() }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
        let lowest = device.minAvailableVideoZoomFactor
        let highest = min(device.maxAvailableVideoZoomFactor, device.activeFormat.videoMaxZoomFactor)
        guard highest >= lowest else { return }
        let zoom = BarcodeScan.zoomFactor(minimumFocusDistance: Double(device.minimumFocusDistance),
                                          fieldOfView: Double(device.activeFormat.videoFieldOfView),
                                          maxZoom: Double(highest))
        device.videoZoomFactor = min(max(CGFloat(zoom), lowest), highest)
    }
}

/// The live picture, kept upright by a rotation coordinator (iPad turned, iPhone in landscape).
struct BarcodeCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> BarcodePreviewView {
        let view = BarcodePreviewView()
        view.backgroundColor = .black
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session = session
        view.follow(BarcodeCapture.camera())
        return view
    }

    func updateUIView(_ view: BarcodePreviewView, context: Context) {}

    static func dismantleUIView(_ view: BarcodePreviewView, coordinator: ()) {
        view.detach()
    }
}

final class BarcodePreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        // layerClass makes the layer a preview layer.
        layer as! AVCaptureVideoPreviewLayer // swiftlint:disable:this force_cast
    }

    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?

    func follow(_ device: AVCaptureDevice?) {
        guard let device else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        self.coordinator = coordinator
        observation = BarcodePreviewView.observe(coordinator) { [weak self] in
            self?.setNeedsLayout()
        }
    }

    func detach() {
        observation?.invalidate()
        observation = nil
        coordinator = nil
        previewLayer.session = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let coordinator, let connection = previewLayer.connection else { return }
        let angle = coordinator.videoRotationAngleForHorizonLevelPreview
        if connection.videoRotationAngle != angle, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    /// The preview angle's changes (they can come on any thread); `changed` runs on the main queue.
    private nonisolated static func observe(_ coordinator: AVCaptureDevice.RotationCoordinator,
                                           changed: @escaping @MainActor @Sendable () -> Void) -> NSKeyValueObservation {
        coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { changed() } }
        }
    }
}

/// The camera in the barcode sheet: the picture once it runs, a frame to aim with, and the way to
/// Settings when Nina may not use the camera.
struct BarcodeCameraView: View {
    let capture: BarcodeCapture?
    let isRunning: Bool
    let access: BarcodeCameraAccess

    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color.black
            if isRunning, let capture {
                BarcodeCameraPreview(session: capture.session)
                    .accessibilityLabel("Camera")
                RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                    .strokeBorder(.white.opacity(0.85), lineWidth: 2)
                    .frame(maxWidth: 260, maxHeight: 130)
                    .padding(NinaSpace.l)
                    .accessibilityHidden(true)
            } else if access == .denied {
                denied
            } else {
                ProgressView()
                    .tint(.white)
            }
        }
    }

    private var denied: some View {
        VStack(spacing: NinaSpace.s) {
            Text("Allow camera access in Settings to scan.")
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
}
#endif
