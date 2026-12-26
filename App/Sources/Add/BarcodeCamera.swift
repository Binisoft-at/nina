#if os(iOS)
import SwiftUI
import UIKit
import AVFoundation
import BinisoftKit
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
//
// Faster and calmer (build 85: "takes too long to open, to scan, seems glitchy"):
// - one session each for the app's run (`BarcodeCapture.scanner`, `.food`), set up the first time
//   and kept, stopped, between sheets; the food camera starts while the sheet before it closes
//   (`warmUp`). Whoever started it last owns it (`claim`): a sheet that closes late never stops
//   the next one's camera.
// - a 1920 × 1080 video preset for both (not the photo preset's full sensor: slower to start,
//   heavier frames); the food camera's stills come from its photo output at that size, more than
//   Nina gets and about what Vision reads (`PhotoLogTemp.visionLongEdge`).
// - the picture is on screen at once, over a quiet placeholder, and attached before the session
//   starts (no spinner, no second set-up when a layer joins a running session).
// - codes are read off the main queue; a code counts once it was read twice in a row
//   (`BarcodeScan.LiveFeed`), and the screen hears only of changes (a few times a second while the
//   same codes stay). The reader looks only where the picture shows (`BarcodeScan.interest`).
// - focus and zoom are set at every start (the camera is shared with other sessions, whose
//   settings would stay): near focus and the close-focus zoom for barcodes; anywhere, unzoomed,
//   for the food camera – a meal photo needs the whole plate.
// - App Log "perf": the first picture after the page showed, and the first code after the picture
//   (`CameraTiming`).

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

/// Owns a capture session (set up and run on its own queue), reads the codes of each frame on
/// another queue and reports steady ones on the main actor: the barcode sheet's first product code
/// after each `start` (`onFound`), the food camera's codes (`onCodes`).
final class BarcodeCapture: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    /// The barcode sheet's camera: one for the app's run, set up the first time it starts.
    static let scanner = BarcodeCapture()
    /// The food camera ("Photo of a Meal"): one for the app's run.
    static let food = BarcodeCapture(takesPhotos: true)
    /// Posted on the main queue once the session has its camera (the preview turns its picture).
    static let configured = Notification.Name("at.binisoft.nina.barcode.configured")

    let session = AVCaptureSession()
    /// The food camera: stills, and every code it sees.
    let takesPhotos: Bool
    private let output = AVCaptureMetadataOutput()
    private let photoOutput: AVCapturePhotoOutput?
    /// Setting up, starting and stopping, stills.
    private let queue = DispatchQueue(label: "at.binisoft.nina.barcode.camera", qos: .userInitiated)
    /// The codes of each frame – never the main queue.
    private let codesQueue = DispatchQueue(label: "at.binisoft.nina.barcode.codes", qos: .userInitiated)

    // Session queue.
    /// Set up once.
    private var isConfigured = false
    private var device: AVCaptureDevice?
    /// Stills being taken, kept until their delegate has finished.
    private var stills: [BarcodeStill] = []

    // Codes queue.
    private var productFeed = BarcodeScan.LiveFeed<String>()
    private var foodFeed = BarcodeScan.LiveFeed<FoodCode>()
    /// The start the frames belong to (`run` when it began).
    private var feedRun = 0

    // Main actor.
    /// The first product code since `start`.
    @MainActor var onFound: ((String) -> Void)?
    /// The food camera: the steady codes of the frames that have any (when they change, and a few
    /// times a second while they stay).
    @MainActor var onCodes: (([FoodCode]) -> Void)?
    /// Who may start and stop the camera now (`claim`).
    @MainActor private var owner = 0
    /// Counts starts and stops: codes of an earlier one never reach the screen.
    @MainActor private var run = 0
    @MainActor private var hasReported = false
    /// Keeps a still upright (the food camera).
    @MainActor private var rotation: AVCaptureDevice.RotationCoordinator?
    @MainActor private var timing: CameraTiming?
    /// The reader's part of the picture as last set.
    @MainActor private var interest = BarcodeScan.Area.whole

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

    // MARK: Who runs the camera

    /// Takes the camera over (a sheet, a warm start): from now on only this owner's `start` and
    /// `stop` count, so a sheet that closes late never stops the next one's camera. The callbacks
    /// are the new owner's to set.
    @MainActor
    func claim() -> Int {
        owner += 1
        onFound = nil
        onCodes = nil
        return owner
    }

    /// Starts the camera before its sheet shows (the sheet that was open closes first:
    /// `AppModel.present`), so the picture is there when it does. Only with access given already;
    /// it stops again after `BarcodeScan.warmFor` unless a sheet has taken it over.
    @MainActor
    func warmUp() {
        guard BarcodeCamera.isAvailable, BarcodeCameraAccess.current == .granted else { return }
        let owner = claim()
        withTiming { timing in
            timing.warmUp(at: Date())
            return nil
        }
        Task { @MainActor in
            _ = await self.start(for: owner, timed: false)
            try? await Task.sleep(for: .seconds(BarcodeScan.warmFor))
            self.stop(for: owner)
        }
    }

    /// Starts the camera for `owner` (set up the first time); false when there is none, it can't
    /// be used or another owner has taken over.
    @MainActor
    func start(for owner: Int, timed: Bool = true) async -> Bool {
        guard owner == self.owner else { return false }
        hasReported = false
        self.run += 1
        let run = self.run
        if takesPhotos, rotation == nil, let device = BarcodeCapture.camera() {
            rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        }
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<BarcodeStart, Never>) in
            queue.async {
                guard self.configure(), let device = self.device else {
                    continuation.resume(returning: BarcodeStart(ready: false, took: 0, wasRunning: false))
                    return
                }
                self.codesQueue.async { self.resetFeeds(run) }
                let wasRunning = self.session.isRunning
                let began = DispatchTime.now().uptimeNanoseconds
                BarcodeCapture.prepare(device, forCodes: !self.takesPhotos)
                if !wasRunning {
                    self.session.startRunning()
                    // Starting can set the camera's format again (another app's or sheet's session
                    // used it meanwhile): only what changed is set again.
                    BarcodeCapture.prepare(device, forCodes: !self.takesPhotos)
                }
                let took = Double(DispatchTime.now().uptimeNanoseconds &- began) / 1_000_000_000
                continuation.resume(returning: BarcodeStart(ready: self.session.isRunning, took: took, wasRunning: wasRunning))
            }
        }
        if timed, result.ready {
            withTiming { timing in
                timing.started(took: result.took, wasRunning: result.wasRunning)
                return nil
            }
        }
        return result.ready
    }

    /// Stops the camera – when `owner` still owns it. The barcode sheet leaves the camera as it
    /// found it (no near focus, no zoom), for the progress photos' camera.
    @MainActor
    func stop(for owner: Int) {
        guard owner == self.owner else { return }
        run += 1
        queue.async {
            guard self.session.isRunning else { return }
            self.session.stopRunning()
            if !self.takesPhotos, let device = self.device {
                BarcodeCapture.prepare(device, forCodes: false)
            }
        }
    }

    // MARK: Stills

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

    // MARK: Codes

    // Called on the codes queue (`setMetadataObjectsDelegate(_:queue: codesQueue)`).
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        let now = Date()
        let run = feedRun
        let objects = metadataObjects.compactMap { $0 as? AVMetadataMachineReadableCodeObject }
        if takesPhotos {
            let codes = objects.compactMap { object -> FoodCode? in
                guard let value = object.stringValue else { return nil }
                return FoodCode.read(value, symbology: BarcodeCapture.symbology(object.type))
            }
            guard let steady = foodFeed.frame(codes, at: now) else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.deliver(steady, run: run) } }
            return
        }
        let codes = objects.compactMap { BarcodeScan.productCode($0.stringValue) }
        guard let code = productFeed.frame(codes, at: now)?.first else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.report(code, run: run) } }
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

    /// A new start: nothing read yet. On the codes queue.
    private func resetFeeds(_ run: Int) {
        feedRun = run
        productFeed.reset()
        foodFeed.reset()
    }

    @MainActor
    private func deliver(_ codes: [FoodCode], run: Int) {
        guard run == self.run, let onCodes else { return }
        withTiming { $0.code(at: Date()) }
        onCodes(codes)
    }

    @MainActor
    private func report(_ code: String, run: Int) {
        guard run == self.run, !hasReported else { return }
        hasReported = true
        withTiming { $0.code(at: Date()) }
        stop(for: owner)
        onFound?(code)
    }

    // MARK: The preview's side

    /// A camera page shows (its preview was made): the first picture is timed from here.
    @MainActor
    func pageShown() {
        withTiming { timing in
            timing.pageShown(at: Date())
            return nil
        }
    }

    /// The preview shows the camera's frames.
    @MainActor
    func pictureShown() {
        withTiming { $0.picture(at: Date()) }
    }

    /// Where the code reader looks: the part of the picture the preview shows (its bounds as the
    /// preview layer converts them; `BarcodeScan.interest`).
    @MainActor
    func lookAt(_ visible: CGRect) {
        let area = BarcodeScan.interest(BarcodeScan.Area(x: Double(visible.origin.x), y: Double(visible.origin.y),
                                                         width: Double(visible.size.width), height: Double(visible.size.height)))
        guard area != interest else { return }
        interest = area
        let rect = CGRect(x: area.x, y: area.y, width: area.width, height: area.height)
        queue.async {
            self.output.rectOfInterest = rect
        }
    }

    /// The App Log line of a timing step ("perf"), if it has one.
    @MainActor
    private func withTiming(_ change: (inout CameraTiming) -> String?) {
        var current = timing ?? CameraTiming(name: takesPhotos ? "Food camera" : "Barcode camera")
        let line = change(&current)
        timing = current
        if let line { AppLog.debug(line, category: "perf") }
    }

    // MARK: Setting up

    /// The back camera with the code reader (and the food camera's photo output); on the session
    /// queue, once.
    private func configure() -> Bool {
        if isConfigured { return true }
        guard let device = BarcodeCapture.camera(),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        // A video preset for both: the live picture and the reader need 1080p, not the photo
        // preset's full sensor (slower to start, heavier frames, a 4:3 picture cut down in the tall
        // sheet). The food camera's stills come from the photo output at this size.
        if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        } else if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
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
        output.setMetadataObjectsDelegate(self, queue: codesQueue)
        // Only types this output offers (another type would raise an exception).
        let wanted: [AVMetadataObject.ObjectType] = takesPhotos
            ? [.ean13, .ean8, .upce, .itf14, .code128, .qr, .dataMatrix]
            : [.ean13, .ean8, .upce, .itf14]
        let offered = output.availableMetadataObjectTypes
        output.metadataObjectTypes = wanted.filter { offered.contains($0) }
        session.commitConfiguration()
        self.device = device
        isConfigured = true
        // A preview attached before this turns its picture now, before the first frame.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: BarcodeCapture.configured, object: self)
        }
        return true
    }

    /// Focus and zoom for what the camera looks at – set at every start, and only what differs
    /// (the camera is shared with the other sessions, whose settings would stay). `forCodes` (the
    /// barcode sheet): continuous focus on near things, and a little zoom when the camera can't
    /// focus close enough (`BarcodeScan.zoomFactor`). The food camera: continuous focus anywhere,
    /// unzoomed – a meal photo needs the whole plate in the picture, not a barcode's zoom (up to
    /// 3×) or a focus held to things close by.
    private static func prepare(_ device: AVCaptureDevice, forCodes: Bool) {
        do { try device.lockForConfiguration() } catch { return }
        defer { device.unlockForConfiguration() }
        if device.focusMode != .continuousAutoFocus, device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }
        if device.isAutoFocusRangeRestrictionSupported {
            let range: AVCaptureDevice.AutoFocusRangeRestriction = forCodes ? .near : .none
            if device.autoFocusRangeRestriction != range { device.autoFocusRangeRestriction = range }
        }
        let lowest = device.minAvailableVideoZoomFactor
        let highest = min(device.maxAvailableVideoZoomFactor, device.activeFormat.videoMaxZoomFactor)
        guard highest >= lowest else { return }
        var zoom: CGFloat = 1
        if forCodes {
            zoom = CGFloat(BarcodeScan.zoomFactor(minimumFocusDistance: Double(device.minimumFocusDistance),
                                                  fieldOfView: Double(device.activeFormat.videoFieldOfView),
                                                  maxZoom: Double(highest)))
        }
        let target = min(max(zoom, lowest), highest)
        if abs(device.videoZoomFactor - target) > 0.001 { device.videoZoomFactor = target }
    }
}

/// How a start went (handed from the session queue to the main actor).
private struct BarcodeStart: Sendable {
    let ready: Bool
    /// Seconds on the session queue.
    let took: TimeInterval
    let wasRunning: Bool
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

/// The live picture, kept upright by a rotation coordinator (iPad turned, iPhone in landscape). It
/// is attached at once – before the session runs – over a clear background, so the quiet
/// placeholder under it shows until the first frame covers it.
struct BarcodeCameraPreview: UIViewRepresentable {
    let capture: BarcodeCapture

    func makeUIView(context: Context) -> BarcodePreviewView {
        let view = BarcodePreviewView()
        view.backgroundColor = .clear
        view.previewLayer.videoGravity = .resizeAspectFill
        view.attach(capture)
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

    private weak var capture: BarcodeCapture?
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observations: [NSKeyValueObservation] = []
    private var configuredObserver: NSObjectProtocol?

    func attach(_ capture: BarcodeCapture) {
        self.capture = capture
        previewLayer.session = capture.session
        capture.pageShown()
        if let device = BarcodeCapture.camera() {
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            self.coordinator = coordinator
            observations.append(BarcodePreviewView.observeAngle(coordinator) { [weak self] in
                self?.setNeedsLayout()
            })
        }
        observations.append(BarcodePreviewView.observePreviewing(previewLayer) { [weak self] in
            self?.previewingChanged()
        })
        configuredObserver = BarcodePreviewView.observeConfigured(capture) { [weak self] in
            self?.turn()
        }
    }

    func detach() {
        observations.forEach { $0.invalidate() }
        observations = []
        if let configuredObserver { NotificationCenter.default.removeObserver(configuredObserver) }
        configuredObserver = nil
        coordinator = nil
        capture = nil
        previewLayer.session = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        turn()
        updateInterest()
    }

    /// The picture upright (once the session has its camera, the layer has a connection).
    private func turn() {
        guard let coordinator, let connection = previewLayer.connection else { return }
        let angle = coordinator.videoRotationAngleForHorizonLevelPreview
        if connection.videoRotationAngle != angle, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    private func previewingChanged() {
        guard previewLayer.isPreviewing else { return }
        turn()
        capture?.pictureShown()
        updateInterest()
    }

    /// The reader looks where this picture shows (only once it shows: before that the layer can't
    /// convert its bounds).
    private func updateInterest() {
        guard let capture, previewLayer.isPreviewing, bounds.width > 0, bounds.height > 0 else { return }
        capture.lookAt(previewLayer.metadataOutputRectConverted(fromLayerRect: previewLayer.bounds))
    }

    /// The preview angle's changes (they can come on any thread); `changed` runs on the main queue.
    private nonisolated static func observeAngle(_ coordinator: AVCaptureDevice.RotationCoordinator,
                                                changed: @escaping @MainActor @Sendable () -> Void) -> NSKeyValueObservation {
        coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { changed() } }
        }
    }

    /// The layer starts (or stops) drawing the camera's frames; `changed` runs on the main queue.
    private nonisolated static func observePreviewing(_ layer: AVCaptureVideoPreviewLayer,
                                                     changed: @escaping @MainActor @Sendable () -> Void) -> NSKeyValueObservation {
        layer.observe(\.isPreviewing, options: [.initial, .new]) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { changed() } }
        }
    }

    /// The session got its camera (posted on the main queue).
    private nonisolated static func observeConfigured(_ capture: BarcodeCapture,
                                                     changed: @escaping @MainActor @Sendable () -> Void) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: BarcodeCapture.configured, object: capture, queue: .main) { _ in
            MainActor.assumeIsolated { changed() }
        }
    }
}

/// Under the live picture until its first frame: a quiet camera symbol on black, no spinner.
struct BarcodeCameraWaiting: View {
    var body: some View {
        Image(systemName: "camera")
            .font(.title2)
            .foregroundStyle(.white.opacity(0.35))
            .accessibilityHidden(true)
    }
}

/// The line when the camera couldn't start (another app is using it, it can't be used right now).
struct BarcodeCameraProblem: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .multilineTextAlignment(.center)
            .padding()
            .background(.thinMaterial, in: .rect(cornerRadius: NinaRadius.inner))
            .padding()
    }
}

/// The camera in the barcode sheet: the picture (a quiet placeholder until its first frame), a
/// frame to aim with, and the way to Settings when Nina may not use the camera.
struct BarcodeCameraView: View {
    let capture: BarcodeCapture?
    let access: BarcodeCameraAccess
    /// The camera didn't start.
    var failed = false

    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color.black
            if access == .denied {
                denied
            } else {
                BarcodeCameraWaiting()
                if access == .granted, let capture {
                    BarcodeCameraPreview(capture: capture)
                        .accessibilityLabel("Camera")
                }
                if failed {
                    BarcodeCameraProblem(text: "The camera couldn't start – type the barcode below.")
                } else {
                    RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                        .strokeBorder(.white.opacity(0.85), lineWidth: 2)
                        .frame(maxWidth: 260, maxHeight: 130)
                        .padding(NinaSpace.l)
                        .accessibilityHidden(true)
                }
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
