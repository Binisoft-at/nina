import SwiftUI
import PhotosUI
import BinisoftKit
import NinaCore

/// Round 10, the food camera (`AppSheet.photoLog`, `AppModel.openPhotoLog(day:meal:)`; docs/AI.md
/// → "Meal photos"). One camera for everything on a plate or a package:
///
/// - iPhone and iPad: the live camera (PhotoLogCamera.swift). A product's barcode – or a QR code
///   naming one – seen live opens the "No AI needed" card at once; a Nina link that only shows
///   something shows its card ("A Nina link", where it goes, **Open**) – nothing opens without that
///   tap; any other code shows a small note and nothing stops.
/// - The shutter, or a photo from the Photos picker (also on the Mac, where an image can be dropped
///   too): the still is read on the device (PhotoLogStill.swift) and `PhotoRoute` decides – a
///   barcode (own food, then Open Food Facts), a link's card, a nutrition label, a code that isn't
///   food, Nina (the review, always), setting Nina up, or search. A step that finds nothing hands
///   over to the next one, with a line on why.
/// - A barcode nobody knows (own foods, Open Food Facts) without a label on the photo: "Take a
///   Photo of the Label" – the food saved from that label keeps the barcode (`labelFor`), so the
///   next scan finds it at once.
/// - Nina looks at the meal in the background (`PhotoLog`): closing the sheet stops nothing – the
///   suggestion then waits on the meal's row and the bar. Nothing is added before the review's Add.
struct PhotoLogSheet: View {
    let day: DayKey
    let meal: String?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var target: LogTarget?
    @State private var stage: PhotoLogStage = .camera
    @State private var flow: PhotoLogFlow?
    /// The live camera's codes (not drawn: the sheet doesn't redraw for every frame with a code).
    @State private var live = PhotoLiveBox()
    /// The still as the camera or the picker gave it (memory only; Nina gets a prepared copy).
    @State private var still: Data?
    /// The still, small, for the sheet.
    @State private var preview: Data?
    @State private var jobID: UUID?
    @State private var pickerItem: PhotosPickerItem?
    /// A picture that couldn't be read or prepared.
    @State private var photoProblem: String?
    @State private var hint: FoodCode?
    /// The code the shown card came from ("Not right? Take a photo instead" ignores it from then on).
    @State private var cardCode: FoodCode?
    /// The barcode nobody knew while the camera waits for a photo of its label: the food saved
    /// from that label keeps it (`PhotoLogFlow(route:ignoring:labelFor:)`).
    @State private var labelFor: String?
    /// The demo screens' drawn meal instead of the live feed.
    @State private var sample: CGImage?
    /// A new card gets fresh state (its amount, its name).
    @State private var cardSerial = 0
    @State private var codesActedOn = 0
    @State private var left = false
    #if os(iOS)
    @State private var camera = PhotoLogCameraModel()
    #endif

    private var photoLog: PhotoLog { PhotoLog.current(app) }
    private var logDay: DayKey { target?.day ?? day }
    private var logMeal: String { target?.meal ?? meal ?? app.suggestedMeal().id }

    var body: some View {
        NavigationStack {
            content
                // Nina's page colour under every page, the camera's too (the bar has no fill of its
                // own): the sheet keeps one colour when a card replaces the camera.
                .ninaListSurface()
                .navigationTitle(PhotoLogFlow.title(for: stage))
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", action: close)
                    }
                }
        }
        .sheetFrame(minWidth: 560, minHeight: 660)
        .onAppear(perform: appear)
        .onDisappear(perform: leave)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await picked(item) }
        }
        .task(id: hint) { await clearHintLater() }
        .sensoryFeedback(NinaHaptic.success, trigger: codesActedOn)
        #if os(iOS)
        .task(id: PhotoLogCameraModel.Run(wanted: wantsCamera, id: camera.runID)) {
            await camera.run(wantsCamera) { codes in handleLive(codes) }
        }
        #endif
    }

    // MARK: Pages

    @ViewBuilder
    private var content: some View {
        if let photoProblem {
            PhotoLogMessagePage(photoProblem, message: "Nothing was sent.", symbol: "photo.badge.exclamationmark",
                                primary: anotherPhoto, secondary: searchInstead)
        } else {
            switch stage {
            case .camera:
                cameraPage
            case .reading:
                PhotoLogWorkingPage(photo: preview, title: PhotoLogFlow.readingText,
                                    detail: "Barcodes and nutrition labels are read on this device.", cancelTitle: nil) {}
            case .lookingUp:
                PhotoLogWorkingPage(photo: preview, title: "Looking up the barcode\u{2026}",
                                    detail: "Your own foods first, then Open Food Facts.", cancelTitle: "Cancel", onCancel: backToCamera)
            case .card(let card):
                FoodCodeCard(card: card, day: logDay, meal: logMeal, language: app.language, note: flow?.note,
                             photoInsteadTitle: photoInsteadTitle, offersNina: canAskNina, onPhotoInstead: backToCamera,
                             onAskNina: askNina, onLogged: { dismiss() })
                    .id(cardSerial)
            case .link(let link):
                // Never opened without this tap (owner's decision): where it goes, Open, another photo.
                PhotoLogMessagePage(PhotoRoute.headline(.link(link)),
                                    message: flow?.message ?? PhotoRoute.detail(.link(link)) ?? "", symbol: "qrcode",
                                    primary: NinaEmptyAction(PhotoLogFlow.openLink, symbol: "arrow.up.forward.app", action: { open(link) }),
                                    secondary: anotherPhoto, more: canAskNina ? [askNinaAction] : [])
            case .labelPhoto(let code):
                PhotoLogMessagePage(PhotoRoute.headline(.labelPhoto(code)),
                                    message: flow?.message ?? PhotoRoute.detail(.labelPhoto(code)) ?? "", symbol: "text.viewfinder",
                                    primary: labelPhotoAction(code), secondary: canAskNina ? askNinaAction : searchInstead,
                                    more: canAskNina ? [searchInstead] : [])
            case .notFood(let code):
                PhotoLogMessagePage(code.liveHint, message: PhotoRoute.detail(.notFood(code)) ?? PhotoLogFlow.cameraHint, symbol: "qrcode",
                                    primary: anotherPhoto, secondary: canAskNina ? askNinaAction : searchInstead,
                                    more: canAskNina ? [searchInstead] : [])
            case .nina:
                ninaPage
            case .setUpAI(let state):
                PhotoLogMessagePage(PhotoRoute.headline(.setUpAI(state)), message: PhotoRoute.detail(.setUpAI(state)) ?? "",
                                    symbol: "sparkles",
                                    primary: NinaEmptyAction("Open Settings \u{2192} AI", symbol: "gearshape", action: { app.present(.aiSettings) }),
                                    secondary: searchInstead, more: [anotherPhoto])
            case .search:
                PhotoLogMessagePage(PhotoRoute.headline(.search),
                                    message: flow?.note ?? PhotoLogFlow.nothingRead,
                                    symbol: "magnifyingglass", primary: searchInstead, secondary: anotherPhoto)
            }
        }
    }

    @ViewBuilder
    private var cameraPage: some View {
        #if os(iOS)
        if BarcodeCamera.isAvailable || sample != nil {
            PhotoLogCameraView(capture: camera.capture, isRunning: camera.isRunning, access: camera.access,
                               failed: camera.failed, hint: hint, sample: sample, isTaking: camera.isTaking,
                               prompt: cameraPrompt, pickerItem: $pickerItem, onShutter: shutter)
        } else {
            PhotoLogPickerPage(pickerItem: $pickerItem, prompt: pickerPrompt) { data in Task { await readStill(data) } }
        }
        #else
        PhotoLogPickerPage(pickerItem: $pickerItem, prompt: pickerPrompt) { data in Task { await readStill(data) } }
        #endif
    }

    /// The line over the shutter: a photo of anything, or of the label a barcode nobody knew is
    /// waiting for.
    private var cameraPrompt: String {
        labelFor == nil ? PhotoLogFlow.cameraHint : PhotoLogFlow.labelHint
    }

    /// The picker's line, the same way.
    private var pickerPrompt: String {
        labelFor == nil ? PhotoLogFlow.pickerHint : PhotoLogFlow.labelPickerHint
    }

    @ViewBuilder
    private var ninaPage: some View {
        let job = jobID.flatMap { photoLog.job($0) }
        switch job?.state {
        case .failed(let problem)?:
            let retries = PhotoLog.canTryAgain(problem)
            PhotoLogMessagePage(PhotoLog.text(problem), message: "Nothing was added.", symbol: "exclamationmark.bubble",
                                primary: retries ? tryAgain : anotherPhoto,
                                secondary: searchInstead, more: retries ? [anotherPhoto] : [])
        case .review(let reviewID)?:
            PhotoLogMessagePage(PhotoLogFlow.reviewReady, message: "Nothing is added until you tap Add.", symbol: "sparkles",
                                primary: NinaEmptyAction("Review", symbol: "checklist", action: { app.openLogReview(reviewID) }))
        case .working(let slow)?:
            PhotoLogWorkingPage(photo: preview, title: PhotoRoute.headline(.ai),
                                detail: slow ? PhotoLogFlow.slowText : "You can close this – Nina's suggestion will wait on Today.",
                                cancelTitle: "Stop", onCancel: stopNina)
        case nil:
            PhotoLogWorkingPage(photo: preview, title: PhotoRoute.headline(.ai), detail: nil, cancelTitle: nil) {}
        }
    }

    // MARK: Ways on

    private var cameraAvailable: Bool {
        #if os(iOS)
        return BarcodeCamera.isAvailable || sample != nil
        #else
        return false
        #endif
    }

    private var photoInsteadTitle: String {
        cameraAvailable ? PhotoLogFlow.takePhotoInstead : PhotoLogFlow.choosePhotoInstead
    }

    private var canAskNina: Bool {
        flow?.hasPhoto == true && flow?.offersNina == true && still != nil
    }

    private var anotherPhoto: NinaEmptyAction {
        NinaEmptyAction(cameraAvailable ? "Take Another Photo" : "Choose Another Photo", symbol: "camera", action: backToCamera)
    }

    private var searchInstead: NinaEmptyAction {
        NinaEmptyAction(PhotoLogFlow.searchInstead, symbol: "magnifyingglass") {
            leave()
            app.openComposer(.photo(day: day, meal: meal))
        }
    }

    private var tryAgain: NinaEmptyAction {
        NinaEmptyAction("Try Again", symbol: "arrow.clockwise", action: retryNina)
    }

    private var askNinaAction: NinaEmptyAction {
        NinaEmptyAction("Ask Nina Instead", symbol: "sparkles", action: askNina)
    }

    /// "Take a Photo of the Label" ("Choose a Photo of the Label" without a camera).
    private func labelPhotoAction(_ code: String) -> NinaEmptyAction {
        NinaEmptyAction(cameraAvailable ? PhotoLogFlow.labelPhotoTitle : PhotoLogFlow.labelChooseTitle, symbol: "camera") {
            photographLabel(code)
        }
    }

    // MARK: The flow

    private func appear() {
        if target == nil { target = app.logTarget(for: .photo(day: day, meal: meal)) }
        left = false
        photoLog.sweep(app: app)
        if app.launch.isDemo, let demo = photoLog.pendingDemo {
            photoLog.pendingDemo = nil
            startDemo(demo)
        } else if let image = photoLog.pendingImage {
            photoLog.pendingImage = nil
            Task { await readStill(image) }
        }
    }

    /// What `stage` needs doing as it shows.
    private func go(_ next: PhotoLogStage) {
        stage = next
        cardSerial += 1
        switch next {
        case .lookingUp(let code):
            Task { await lookUp(code) }
        case .link(let link):
            // Its card only: "Take Another Photo" ignores this code from then on, live and on a still.
            cardCode = .link(link)
        case .nina:
            Task { await startNina() }
        default:
            break
        }
    }

    /// A step found nothing: the next one, with why.
    private func moveOn(_ reason: String) {
        guard var flow else {
            go(.search)
            return
        }
        let next = flow.route.after(flow.step).first
        flow.moveOn(because: PhotoLogFlow.lookupNote(reason, next: next))
        self.flow = flow
        go(flow.stage)
    }

    /// The barcode: your own food with it, else Open Food Facts (never in the demo).
    private func lookUp(_ code: String) async {
        cardCode = .product(code)
        if let own = app.ownFood(barcode: code) {
            go(.card(.own(own)))
            return
        }
        if app.launch.isDemo {
            go(.card(PhotoLogDemo.product))
            return
        }
        let result = await BarcodeService.product(code)
        AppLog.info("Photo log: barcode lookup \(result.logName)", category: "barcode")
        guard stage == .lookingUp(code) else { return }
        switch result {
        case .found(let draft, let score):
            go(.card(.product(draft, nutriScore: score)))
        case .notFound(let text), .problem(let text):
            moveOn(text)
        }
    }

    /// The still from the shutter, the picker or a drop: read on the device, then its route.
    private func readStill(_ data: Data) async {
        stopCamera()
        photoProblem = nil
        hint = nil
        still = data
        preview = nil
        stage = .reading
        let began = Date()
        guard let reading = await PhotoLogStill.read(data) else {
            still = nil
            photoProblem = PhotoLogFlow.unreadablePhoto
            return
        }
        AppLog.debug("Food camera: photo read on the device in \(CameraTiming.ms(Date().timeIntervalSince(began)))", category: "perf")
        preview = reading.preview
        AppLog.info(reading.logLine, category: "ai")
        // A product or a link the person turned away from ("Not right?", "Take Another Photo") isn't
        // offered again; a photo taken for a label keeps the barcode nobody knew.
        let flow = PhotoLogFlow(route: PhotoRoute.plan(codes: reading.codes, label: reading.label, ai: PhotoLog.aiState(app)),
                                ignoring: live.codes.ignored, labelFor: labelFor)
        self.flow = flow
        go(flow.stage)
    }

    private func picked(_ item: PhotosPickerItem) async {
        pickerItem = nil
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            photoProblem = PhotoLogFlow.unreadablePhoto
            return
        }
        await readStill(data)
    }

    /// "Ask Nina instead" on a card or a code's note: the same photo.
    private func askNina() {
        guard var flow else { return }
        flow.jump(to: .ai)
        self.flow = flow
        go(.nina)
    }

    private func startNina() async {
        guard jobID == nil else { return }
        let prepared: PhotoLogStill.Prepared
        if sample != nil, let demo = PhotoLogSample.prepared() {
            prepared = demo
        } else {
            guard let still else {
                photoProblem = PhotoLogFlow.unreadablePhoto
                return
            }
            switch await PhotoLogStill.prepare(still) {
            case .success(let ready):
                prepared = ready
            case .failure(.tooLarge):
                photoProblem = PhotoLogFlow.photoTooLarge
                return
            case .failure(.unreadable):
                photoProblem = PhotoLogFlow.unreadablePhoto
                return
            }
        }
        guard stage == .nina, !left else { return }
        let id = photoLog.send(prepared, request: PhotoLog.request(day: day, meal: meal, app: app), app: app)
        photoLog.shownInSheet = id
        jobID = id
    }

    private func retryNina() {
        guard let jobID else { return }
        photoLog.shownInSheet = jobID
        photoLog.retry(jobID, app: app)
    }

    private func stopNina() {
        if let jobID { photoLog.stop(jobID) }
        jobID = nil
        backToCamera()
    }

    /// "Take a Photo of the Label": back to the camera, where the barcode is ignored (as after any
    /// card); the label on the next photo keeps it.
    private func photographLabel(_ code: String) {
        cardCode = .product(code)
        backToCamera()
        labelFor = code
    }

    /// Opens a show-only Nina link – only from its card's Open – once the sheet has closed.
    private func open(_ link: NinaLink) {
        stopCamera()
        left = true
        let model = app
        model.sheet = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            model.open(link)
        }
    }

    /// Back to the camera (or the picker): the code of the card shown is ignored from now on.
    private func backToCamera() {
        if let jobID { photoLog.end(jobID) }
        jobID = nil
        live.codes.resume(ignoring: cardCode)
        cardCode = nil
        flow = nil
        still = nil
        preview = nil
        photoProblem = nil
        hint = nil
        stage = .camera
        #if os(iOS)
        camera.runAgain()
        #endif
    }

    private func close() {
        leave()
        dismiss()
    }

    /// The sheet goes: the camera stops; Nina keeps looking (the suggestion waits on Today); a
    /// failed request's photo goes.
    private func leave() {
        stopCamera()
        guard !left else { return }
        left = true
        guard let jobID, let job = photoLog.job(jobID) else { return }
        switch job.state {
        case .working:
            photoLog.shownInSheet = nil
            app.toasts.show("Nina keeps looking – the suggestion will wait on Today", symbol: "sparkles")
        case .failed:
            photoLog.end(jobID)
        case .review:
            // The review waits in the quick log (with its thumbnail); the photo stays in its file.
            photoLog.forget(jobID)
        }
    }

    // MARK: Live codes

    private func handleLive(_ codes: [FoodCode]) {
        guard stage == .camera, photoProblem == nil else { return }
        switch live.codes.saw(codes, at: Date()) {
        case .act(let code):
            stopCamera()
            hint = nil
            cardCode = code
            // Another code: no label is awaited any more.
            labelFor = nil
            still = nil
            preview = nil
            codesActedOn += 1
            let flow = PhotoLogFlow(live: code)
            self.flow = flow
            go(flow.stage)
        case .hint(let code):
            hint = code
        case .clearHint:
            hint = nil
        case .none:
            break
        }
    }

    /// The note goes a moment after its code left the picture.
    private func clearHintLater() async {
        while hint != nil {
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return }
            if live.codes.tick(at: Date()) == .clearHint { hint = nil }
        }
    }

    // MARK: The demo

    private func startDemo(_ demo: PhotoLogDemo) {
        switch demo {
        case .camera:
            sample = PhotoLogSample.meal()
            stage = .camera
        case .code:
            let flow = PhotoLogFlow(live: .product(PhotoLogDemo.productCode))
            self.flow = flow
            cardCode = .product(PhotoLogDemo.productCode)
            stage = .card(PhotoLogDemo.product)
            cardSerial += 1
        case .label:
            sample = PhotoLogSample.meal()
            still = PhotoLogSample.mealJPEG(longEdge: 640)
            let reading = PhotoLogDemo.labelReading
            flow = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: reading, ai: PhotoLog.aiState(app)))
            stage = .card(.label(reading))
            cardSerial += 1
        case .link, .unknown:
            // A Nina link's card as the live camera shows it; a barcode nobody knows, after its lookup.
            sample = PhotoLogSample.meal()
            guard let flow = demo.flow else { return }
            self.flow = flow
            cardCode = demo == .link ? .link(PhotoLogDemo.demoLink) : .product(PhotoLogDemo.productCode)
            stage = flow.stage
            cardSerial += 1
        case .review:
            break
        }
    }

    // MARK: The camera (iPhone, iPad)

    private func stopCamera() {
        #if os(iOS)
        camera.stop()
        #endif
    }

    #if os(iOS)
    /// The camera runs while its page shows (not in the demo: the drawn meal stands in).
    private var wantsCamera: Bool {
        BarcodeCamera.isAvailable && stage == .camera && photoProblem == nil && sample == nil && !app.launch.isDemo && !left
    }

    private func shutter() {
        if sample != nil {
            // The demo: the drawn meal as the still.
            guard let data = PhotoLogSample.mealJPEG() else { return }
            Task { await readStill(data) }
            return
        }
        Task {
            let pressed = Date()
            guard let data = await camera.takePhoto() else {
                app.toasts.show("Couldn't take the photo – try again", symbol: "camera")
                return
            }
            AppLog.debug("Food camera: photo taken in \(CameraTiming.ms(Date().timeIntervalSince(pressed)))", category: "perf")
            await readStill(data)
        }
    }
    #endif
}

/// The live camera's codes (`PhotoLiveCodes`), kept out of SwiftUI's state: the camera reports
/// steady codes a few times a second while they are in view, and only a changed note
/// (`PhotoLogSheet.hint`) needs drawing.
private final class PhotoLiveBox {
    var codes = PhotoLiveCodes()
}
