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
//
// Round 10, the food camera (`BarcodeCapture(takesPhotos: true)`, PhotoLogCamera.swift): the same
// session with a photo output for stills, and every code of each frame reported as a `FoodCode`
// (QR, Data Matrix and Code 128 too) – the sheet decides what to do (`PhotoLiveCodes`); it never
// stops by itself. The still comes back as the camera's file data and is prepared off the main
// actor (PhotoLogStill.swift: downscaled, re-encoded without metadata).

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
    /// The food camera: stills, and every code it sees.
    let takesPhotos: Bool
    private let output = AVCaptureMetadataOutput()
    private let photoOutput: AVCapturePhotoOutput?
    private let queue = DispatchQueue(label: "at.binisoft.nina.barcode.camera")
    /// Set up once (session queue).
    private var isConfigured = false
    /// Stills being taken (session queue), kept until their delegate has finished.
    private var stills: [BarcodeStill] = []
    /// The first product code since `start`.
    @MainActor var onFound: ((String) -> Void)?
    /// The food camera: the codes of each frame that has any.
    @MainActor var onCodes: (([FoodCode]) -> Void)?
    @MainActor private var hasReported = false
    /// Keeps a still upright (the food camera).
    @MainActor private var rotation: AVCaptureDevice.RotationCoordinator?

    /// `takesPhotos`: the food camera (round 10) – a photo output, all codes, no stop of its own.
    init(takesPhotos: Bool = false) {
        self.takesPhotos = takesPhotos
        self.photoOutput = takesPhotos ? AVCapturePhotoOutput() : nil
        super.init()
    }

    /// The back camera.
    static func camera() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    /// Starts the camera (set up the first time); false when there is none or it can't be used.
    @MainActor
    func start() async -> Bool {
        hasReported = false
        if takesPhotos, rotation == nil, let device = BarcodeCapture.camera() {
            rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        }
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

    /// The food camera's still: the camera's file data (nil when there is no camera, it isn't
    /// running or the capture failed). Upright as the phone is held.
    @MainActor
    func capturePhoto() async -> Data? {
        guard takesPhotos else { return nil }
        let angle = rotation?.videoRotationAngleForHorizonLevelCapture
        return await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
            queue.async {
                // Without an active video connection `capturePhoto` raises an exception (the
                // output couldn't be added, or the session was interrupted).
                guard self.session.isRunning, let photoOutput = self.photoOutput,
                      self.session.outputs.contains(photoOutput),
                      let connection = photoOutput.connection(with: .video), connection.isEnabled, connection.isActive else {
                    continuation.resume(returning: nil)
                    return
                }
                if let angle, connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                let still = BarcodeStill { [weak self] finished, data in
                    self?.queue.async { self?.stills.removeAll { $0 === finished } }
                    continuation.resume(returning: data)
                }
                self.stills.append(still)
                photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: still)
            }
        }
    }

    // Called on the main queue (`setMetadataObjectsDelegate(_:queue: .main)`).
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        let objects = metadataObjects.compactMap { $0 as? AVMetadataMachineReadableCodeObject }
        let codes = objects.compactMap(\.stringValue)
        guard !codes.isEmpty else { return }
        if takesPhotos {
            let found = objects.compactMap { object -> FoodCode? in
                guard let value = object.stringValue else { return nil }
                return FoodCode.read(value, symbology: BarcodeCapture.symbology(object.type))
            }
            if Thread.isMainThread {
                MainActor.assumeIsolated { self.onCodes?(found) }
            } else {
                DispatchQueue.main.async { MainActor.assumeIsolated { self.onCodes?(found) } }
            }
            return
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated { self.report(codes) }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { self.report(codes) } }
        }
    }

    /// A product's barcode, a QR code, a Data Matrix code.
    static func symbology(_ type: AVMetadataObject.ObjectType) -> FoodCode.Symbology {
        switch type {
        case .qr: return .qr
        case .dataMatrix: return .dataMatrix
        case .ean13, .ean8, .upce, .itf14, .code128: return .linear
        default: return .other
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
        if takesPhotos, session.canSetSessionPreset(.photo) {
            session.sessionPreset = .photo
        } else if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        }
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
        if let photoOutput, session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        output.setMetadataObjectsDelegate(self, queue: .main)
        // Only types this output offers (another type would raise an exception).
        let wanted: [AVMetadataObject.ObjectType] = takesPhotos
            ? [.ean13, .ean8, .upce, .itf14, .code128, .qr, .dataMatrix]
            : [.ean13, .ean8, .upce, .itf14]
        let offered = output.availableMetadataObjectTypes
        output.metadataObjectTypes = wanted.filter { offered.contains($0) }
        session.commitConfiguration()
        BarcodeCapture.focusClose(device, wholePlate: takesPhotos)
        isConfigured = true
        return true
    }

    /// Continuous focus on near things, and a little zoom when the camera can't focus close enough.
    /// `wholePlate` (the food camera): continuous focus only – a meal photo needs the whole plate
    /// in the picture, not a barcode's zoom (up to 3×) or a focus held to things close by.
    private static func focusClose(_ device: AVCaptureDevice, wholePlate: Bool = false) {
        do { try device.lockForConfiguration() } catch { return }
        defer { device.unlockForConfiguration() }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        guard !wholePlate else { return }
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

/// One still of the food camera: the photo's file data once the capture has finished (nil when it
/// failed). Called on the camera's own queue.
private final class BarcodeStill: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let finished: (BarcodeStill, Data?) -> Void
    private var data: Data?
    private var isDone = false

    init(finished: @escaping (BarcodeStill, Data?) -> Void) {
        self.finished = finished
        super.init()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil else { return }
        data = photo.fileDataRepresentation()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        guard !isDone else { return }
        isDone = true
        finished(self, data)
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
