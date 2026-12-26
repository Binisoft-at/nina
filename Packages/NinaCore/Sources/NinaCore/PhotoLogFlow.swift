import Foundation

// Round 10 (photo logging): the food camera's flow – shared by the iPhone and iPad camera, the
// Photos picker (also on the Mac) and an image dropped onto Log Food on the Mac.
//
//   live camera ─ a product's code seen live ─────────────────────▶ the "No AI needed" card
//               ─ a Nina link that only shows something ───────────▶ its card: Open (a tap) or back
//               ─ another code ─▶ a small note while it is in view (nothing stops)
//   shutter / a picked photo ─▶ codes and text read on the device ─▶ `PhotoRoute.plan`
//     product ─▶ own food or Open Food Facts ─ unknown ─▶ the next step of the route: the label on
//                the photo, else "Take a Photo of the Label" (the food saved from it keeps the code)
//     link    ─▶ its card, as above (never opened without the tap)
//     label   ─▶ the label card (no AI)
//     Nina    ─▶ "Nina is looking at your meal…" ─▶ the review (always, with the photo)
//     set up  ─▶ "To read a meal photo, set up Ask Nina" + Search instead
//     search  ─▶ Log Food's search
//
// The photo stays in a device-only temp file of the job (Caches, excluded from backups) until the
// review is added, cancelled or expires; it is never synced and never logged. Pure, tested; the
// app part is App/Sources/Add/PhotoLog*.swift and App/Sources/AI/PhotoLog.swift.

extension PhotoRoute.AIState {
    /// Whether Nina can read a meal photo on this device: exactly what Ask Nina needs – "Use AI in
    /// Nina" on, a key, the consent of the current version (`AIAssistant.consentVersion`; an older
    /// one asks again) and a model, in the order Settings → AI asks for them.
    public static func device(aiEnabled: Bool, available: Bool = true, hasKey: Bool, consentVersion: Int?,
                              hasModel: Bool, required: Int = AIAssistant.consentVersion) -> PhotoRoute.AIState {
        guard available else { return .unavailable }
        guard aiEnabled else { return .off }
        guard hasKey else { return .needsKey }
        guard let consentVersion, consentVersion >= required else { return .needsConsent }
        guard hasModel else { return .needsModel }
        return .ready
    }

    /// Settings → AI would fix it.
    public var needsSetUp: Bool {
        switch self {
        case .needsKey, .needsConsent, .needsModel: true
        case .ready, .off, .unavailable: false
        }
    }
}

// MARK: - The live camera

/// What the live camera does with the codes it sees, frame by frame: a product's code or a Nina
/// link that only shows something is acted on once (the product's lookup, the link's card – the
/// link itself opens only with a tap on Open); any other code shows its note while it is in view
/// (and `hintFor` after); a code the person turned away from ("Not right? Take a photo instead",
/// "Take Another Photo", "Take a Photo of the Label") is ignored from then on. The camera hands
/// on only codes read steadily (`BarcodeScan.LiveFeed`: twice in a row), and the note shown stays
/// while its code is in view – two codes in the picture don't swap it from frame to frame.
public struct PhotoLiveCodes: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case none
        /// Stop and act: look the product up, or show the link's card.
        case act(FoodCode)
        /// Show (or keep) this code's note.
        case hint(FoodCode)
        /// The note goes.
        case clearHint
    }

    /// A note stays this long after its code left the picture (no flicker while the hand moves).
    public static let hintFor: TimeInterval = 2.5

    public private(set) var hint: FoodCode?
    public private(set) var hintSeenAt: Date?
    /// Acted on already: nothing more until `resume()`.
    public private(set) var isPaused = false
    /// Products and links the person chose not to use; never acted on again in this sheet.
    public private(set) var ignored: Set<FoodCode> = []

    public init() {}

    /// The codes of one frame.
    public mutating func saw(_ codes: [FoodCode], at now: Date) -> Action {
        guard !isPaused else { return .none }
        let fresh = codes.filter { code in
            if ignored.contains(code) { return false }
            if case .link(let link) = code, PhotoRoute.isCamera(link) { return false }
            return true
        }
        if let code = PhotoRoute.liveCode(fresh) {
            isPaused = true
            hint = nil
            hintSeenAt = nil
            return .act(code)
        }
        if let best = FoodCode.best(fresh) {
            // The note shown stays while its code is still in the picture, unless a code that
            // counts for more joins it: two codes in view don't swap the note from frame to frame.
            let shown: FoodCode
            if let hint, fresh.contains(hint), best.rank <= hint.rank {
                shown = hint
            } else {
                shown = best
            }
            let changed = shown != hint
            hint = shown
            hintSeenAt = now
            return changed ? .hint(shown) : .none
        }
        return tick(at: now)
    }

    /// Time passed without a code: the note goes `hintFor` after its code was last seen.
    public mutating func tick(at now: Date) -> Action {
        guard let seen = hintSeenAt, hint != nil else { return .none }
        guard now.timeIntervalSince(seen) >= Self.hintFor else { return .none }
        hint = nil
        hintSeenAt = nil
        return .clearHint
    }

    /// Back to the camera: codes count again – except `ignoring`, which the person turned away from.
    public mutating func resume(ignoring code: FoodCode? = nil) {
        isPaused = false
        hint = nil
        hintSeenAt = nil
        if let code { ignored.insert(code) }
    }
}

// MARK: - The sheet's flow

/// What the food camera's sheet shows.
public enum PhotoLogStage: Equatable, Sendable {
    /// The live camera (iPhone, iPad) or the way to pick a photo.
    case camera
    /// The still is being read on the device.
    case reading
    /// Looking the barcode up: own foods, then Open Food Facts.
    case lookingUp(String)
    /// "No AI needed": a product or a label's values.
    case card(PhotoFoodCard)
    /// A Nina link's card: where it goes, Open (nothing opens before that tap), another photo.
    case link(NinaLink)
    /// Nobody knows this barcode: "Take a Photo of the Label" – the food saved from the label keeps it.
    case labelPhoto(String)
    /// A code that isn't for food.
    case notFood(FoodCode)
    /// "Nina is looking at your meal…".
    case nina
    /// "To read a meal photo, set up Ask Nina" – with Search instead.
    case setUpAI(PhotoRoute.AIState)
    /// Nothing more to try: search for the food (with what Nina or the lookup said).
    case search
}

/// One photo's way through `PhotoRoute`: the step it is on, the fallback when a step finds
/// nothing, and a line on why the sheet moved on ("Open Food Facts doesn't know this barcode").
public struct PhotoLogFlow: Equatable, Sendable {
    public private(set) var route: PhotoRoute
    public private(set) var step: PhotoRoute.Step
    /// The route came from a photo (a live code has none: Nina and the label need one).
    public let hasPhoto: Bool
    /// The product barcode on the photo ("" without one) – or the one a label photo was taken
    /// for (`labelFor`). A label read after that barcode wasn't known keeps it, so the food saved
    /// from the label is found by its barcode next time.
    public let barcode: String
    /// Why the flow moved on, shown above the next step.
    public private(set) var note: String?

    /// A still's flow. `ignoring`: products and links the person turned away from in this sheet
    /// (`PhotoLiveCodes.ignored`) – not offered again (the label after them still is).
    /// `labelFor`: the barcode nobody knew when this photo was taken for its label
    /// (`PhotoRoute.Step.labelPhoto`). It isn't looked up again, and the food saved from the label
    /// keeps it – unless the photo shows another product's barcode, which wins (it's the code on
    /// this package). A photo without a label then asks again (`noLabelRead`), with Nina and
    /// search still offered after it.
    public init(route: PhotoRoute, ignoring: Set<FoodCode> = [], labelFor: String? = nil) {
        let carried = labelFor.flatMap { $0.isEmpty ? nil : $0 }
        let onPhoto = route.steps.lazy.compactMap { step -> String? in
            if case .product(let code) = step { return code }
            return nil
        }.first
        var steps = route.steps.filter { step in
            switch step {
            case .product(let code), .labelPhoto(let code):
                if ignoring.contains(.product(code)) { return false }
                if let carried, PhotoLogFlow.sameBarcode(code, carried) { return false }
                return true
            case .link(let link):
                return !ignoring.contains(.link(link))
            default:
                return true
            }
        }
        var note: String?
        let readsSomething = steps.contains { step in
            switch step {
            case .product, .label: return true
            default: return false
            }
        }
        if let carried, !readsSomething {
            // Taken for the label, but no label on it: the same ask again; Nina and search stay after it.
            let rest = steps.filter { step in
                switch step {
                case .ai, .setUpAI, .search: return true
                default: return false
                }
            }
            steps = [.labelPhoto(carried)] + rest
            note = PhotoLogFlow.noLabelRead
        }
        let planned = PhotoRoute(steps: steps)
        self.route = planned
        self.step = planned.first
        self.hasPhoto = true
        self.barcode = onPhoto ?? carried ?? ""
        self.note = note
    }

    /// The same product's barcode, also in another form (`BarcodeScan.variants`: UPC-A and its
    /// EAN-13 with a leading 0, UPC-E).
    public static func sameBarcode(_ lhs: String, _ rhs: String) -> Bool {
        lhs == rhs || BarcodeScan.variants(lhs).contains(rhs) || BarcodeScan.variants(rhs).contains(lhs)
    }

    /// A code the live camera acted on (no photo to read): a product's lookup, then – nobody
    /// knows it – the ask for a photo of its label, then search; a link's card; then search.
    public init(live code: FoodCode) {
        let steps: [PhotoRoute.Step]
        switch code {
        case .product(let digits): steps = [.product(digits), .labelPhoto(digits)]
        case .link(let link): steps = [.link(link)]
        default: steps = [.notFood(code)]
        }
        let route = PhotoRoute(steps: steps + [.search])
        self.route = route
        self.step = route.first
        self.hasPhoto = false
        self.barcode = code.productCode ?? ""
    }

    /// What the sheet shows for the current step.
    public var stage: PhotoLogStage { Self.stage(for: step, barcode: barcode) }

    /// `barcode`: the photo's product barcode, for a label card (`PhotoFoodCard.label(_:barcode:)`).
    public static func stage(for step: PhotoRoute.Step, barcode: String = "") -> PhotoLogStage {
        switch step {
        case .product(let code): .lookingUp(code)
        case .link(let link): .link(link)
        case .label(let reading): .card(.label(reading, barcode: barcode))
        case .labelPhoto(let code): .labelPhoto(code)
        case .notFood(let code): .notFood(code)
        case .ai: .nina
        case .setUpAI(let state): .setUpAI(state)
        case .search: .search
        }
    }

    /// The current step found nothing (`because`: the line to show): the next one. Search is
    /// always last and stays.
    @discardableResult
    public mutating func moveOn(because reason: String? = nil) -> PhotoLogStage {
        let rest = route.after(step)
        route = rest
        step = rest.first
        if let reason { note = reason }
        return stage
    }

    /// Straight to a step further on ("Ask Nina instead" on a card): the steps before it are skipped.
    @discardableResult
    public mutating func jump(to target: PhotoRoute.Step) -> PhotoLogStage {
        guard let index = route.steps.firstIndex(of: target) else { return stage }
        route = PhotoRoute(steps: Array(route.steps[index...]))
        step = target
        note = nil
        return stage
    }

    /// Whether a step later in the route sends the photo to Nina ("Ask Nina instead").
    public var offersNina: Bool { route.offersNina }

    /// The page's line for the current step: why the flow came here (`note`), then the step's own
    /// line ("Open Food Facts doesn't know … yet. Photograph the nutrition table …").
    public var message: String? {
        let parts = [note, PhotoRoute.detail(step)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

// MARK: - Words

extension PhotoLogFlow {
    /// The request's text in the quick log queue (the review's job, the meal row): never the photo.
    public static let requestText = "Meal photo"
    /// The camera's title (and the entry points' name).
    public static let title = "Photo of a Meal"
    /// The title while a barcode is looked up and on its card.
    public static let barcodeTitle = "Barcode"
    /// The title on a nutrition label's card.
    public static let labelTitle = "Nutrition Label"

    /// The sheet's title for what it shows: a barcode's or a label's card says so; every other
    /// page is the camera's ("Photo of a Meal").
    public static func title(for stage: PhotoLogStage) -> String {
        switch stage {
        case .lookingUp, .labelPhoto: return barcodeTitle
        case .card(let card): return card.isLabel ? labelTitle : barcodeTitle
        default: return title
        }
    }
    /// The card's way back to the camera.
    public static let takePhotoInstead = "Not right? Take a photo instead"
    /// The same on the Mac and without a camera.
    public static let choosePhotoInstead = "Not right? Choose a photo instead"
    public static let searchInstead = "Search Instead"
    /// Under the shutter.
    public static let cameraHint = "Take a photo of your meal, a barcode or a nutrition label."
    /// The picker's line where there is no camera (the Mac, the simulator).
    public static let pickerHint = "Choose a photo of your meal, a barcode or a nutrition label."
    /// While the still is read on the device.
    public static let readingText = "Reading the photo…"
    /// While Nina looks, after `AIPhotoLog.softLimit`.
    public static let slowText = "Still looking – a photo takes a little longer."
    /// A photo the device couldn't read as an image.
    public static let unreadablePhoto = "Couldn't read this picture – try another photo"
    /// A photo that stays too large even small (`AIPhotoPrep.next` → `.tooLarge`).
    public static let photoTooLarge = "This picture is too large to send – try another photo"
    /// What the sheet says once the review waits (closed sheet: a toast).
    public static let reviewReady = "Nina's suggestion is ready to check"

    /// The search page's line when nothing moved the flow on ("Use AI in Nina" off asks for nothing).
    public static let nothingRead = "No barcode or nutrition table on this photo."

    /// A Nina link's card: the one way it opens.
    public static let openLink = "Open"
    /// The ask after a barcode nobody knows (`PhotoRoute.Step.labelPhoto`).
    public static let labelPhotoTitle = "Take a Photo of the Label"
    /// The same on the Mac and without a camera.
    public static let labelChooseTitle = "Choose a Photo of the Label"
    /// Under the shutter while the camera waits for that label.
    public static let labelHint = "Take a photo of the nutrition table on the package."
    /// The picker's line for it (the Mac, the simulator).
    public static let labelPickerHint = "Choose a photo of the nutrition table on the package."
    /// A photo taken for the label without one on it.
    public static let noLabelRead = "No nutrition table on this photo – try again a little closer."

    /// Why the flow moved on after a barcode lookup found nothing: Open Food Facts doesn't know
    /// it, or has no values for it.
    /// The lookup's own sentence ends with a full stop ("Open Food Facts doesn't know … yet."): it
    /// goes before the dash.
    public static func lookupNote(_ text: String, next: PhotoRoute.Step) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentence = trimmed.hasSuffix(".") ? String(trimmed.dropLast()) : trimmed
        switch next {
        case .label: return sentence + " – here's what the label says."
        case .ai: return sentence + " – Nina is looking at the photo."
        default: return trimmed
        }
    }
}

// MARK: - The photo's temp file

/// The device-only temp files of photo jobs: `<job id>.jpg` in Caches/PhotoLog, excluded from
/// backups. Which ones may go: any that isn't a running request or a review that still waits,
/// and every file older than a review can wait (`LogReview.keptFor`).
public enum PhotoLogTemp {
    public static let folder = "PhotoLog"
    public static let fileExtension = "jpg"

    public static func fileName(_ id: UUID) -> String {
        id.uuidString + "." + fileExtension
    }

    /// The job id of a temp file's name; nil for anything else (it goes).
    public static func id(fromFileName name: String) -> UUID? {
        guard name.hasSuffix("." + fileExtension) else { return nil }
        return UUID(uuidString: String(name.dropLast(fileExtension.count + 1)))
    }

    /// The files to delete: names that aren't a job's, jobs not in `keeping`, and anything older
    /// than `maxAge`.
    public static func stale(_ files: [(name: String, modified: Date)], keeping: Set<UUID>, now: Date,
                             maxAge: TimeInterval = LogReview.keptFor) -> [String] {
        files.filter { file in
            guard let id = id(fromFileName: file.name), keeping.contains(id) else { return true }
            return now.timeIntervalSince(file.modified) >= maxAge
        }.map(\.name)
    }

    /// The long edge Vision reads the still at (codes and small print stay sharp).
    public static let visionLongEdge = 2048
    /// The long edge of the review's thumbnail.
    public static let thumbnailLongEdge = 320
}

// MARK: - The demo screens

// Round 10: the food camera's demo screens (no camera and no network in CI) – where each one
// starts, a made-up product for the "No AI needed" card and a made-up nutrition table as on-device
// text recognition would read it. Names, brand and values are invented.

/// Where a demo screen of the food camera starts.
public enum PhotoLogDemo: String, CaseIterable, Equatable, Sendable {
    /// `-DemoScreen photo-camera`: the camera with the drawn sample meal instead of the live feed.
    case camera = "photo-camera"
    /// `photo-code`: the "No AI needed" card of a made-up product.
    case code = "photo-code"
    /// `photo-label`: the label card from a canned text.
    case label = "photo-label"
    /// `photo-review`: Nina's review of the sample meal with three foods.
    case review = "photo-review"
    /// `photo-link`: the card of a Nina link (nina://today) seen live – nothing opens before Open.
    case link = "photo-link"
    /// `photo-unknown`: a barcode nobody knows – the ask for a photo of its label.
    case unknown = "photo-unknown"

    public init?(screen: String) {
        self.init(rawValue: screen)
    }

    /// A made-up barcode (GS1's "restricted circulation" range 200–299: never a real product).
    public static let productCode = "2000000000015"

    /// `photo-link`'s link.
    public static let demoLink = NinaLink.today(day: nil)
    /// `photo-unknown`'s lookup answer, as Open Food Facts' lookup words it.
    public static let unknownLookupText = "Open Food Facts doesn't know \(productCode) yet."

    /// The flow a demo screen starts on: the link's card, or the ask for a label photo after the
    /// lookup found nothing; nil for the others (the sheet builds those itself).
    public var flow: PhotoLogFlow? {
        switch self {
        case .link:
            return PhotoLogFlow(live: .link(Self.demoLink))
        case .unknown:
            var flow = PhotoLogFlow(live: .product(Self.productCode))
            flow.moveOn(because: PhotoLogFlow.lookupNote(Self.unknownLookupText, next: .labelPhoto(Self.productCode)))
            return flow
        case .camera, .code, .label, .review:
            return nil
        }
    }

    /// A made-up oat drink: per 100 ml, a glass and the litre pack, Nutri-Score B.
    public static var product: PhotoFoodCard {
        let draft = FoodDraft(name: "Oat drink barista", nameDE: "Haferdrink Barista", brand: "Demo Farm", category: .beverages,
                              unit: .milliliter,
                              nutrients: NutrientValues([.energy: 59, .protein: 1, .carbs: 6.6, .sugar: 3.3, .fat: 3, .fiber: 0.8,
                                                         .sodium: 40]),
                              servings: [Serving(en: "glass (200 ml)", de: "Glas (200 ml)", amount: 200),
                                         Serving(en: "package (1 l)", de: "Packung (1 l)", amount: 1000)],
                              barcode: productCode, notes: "From Open Food Facts (ODbL). Check the values against the package.")
        return .product(draft, nutriScore: .b)
    }

    /// Made-up crackers' table as the text recognition reads it, line by line.
    public static let labelText = """
    Nährwerte / Nutrition information
    pro 100 g / per 100 g | pro Portion 30 g / per serving 30 g
    Brennwert / Energy 1.850 kJ / 441 kcal 555 kJ / 132 kcal
    Fett / Fat 16 g 4,8 g
    davon gesättigte Fettsäuren / of which saturates 1,8 g 0,5 g
    Kohlenhydrate / Carbohydrate 60 g 18 g
    davon Zucker / of which sugars 3,2 g 1,0 g
    Ballaststoffe / Fibre 6,5 g 2,0 g
    Eiweiß / Protein 11 g 3,3 g
    Salz / Salt 1,4 g 0,42 g
    """

    /// The label as read (the same values built by hand should the reader ever change).
    public static var labelReading: NutritionLabelText.Reading {
        NutritionLabelText.read(labelText) ?? NutritionLabelText.Reading(
            per100: NutrientValues([.energy: 441, .fat: 16, .saturatedFat: 1.8, .carbs: 60, .sugar: 3.2, .fiber: 6.5, .protein: 11,
                                    .sodium: NutrientValues.sodium(fromSalt: 1.4)]),
            portion: 30, lines: [.energy, .fat, .saturatedFat, .carbs, .sugar, .fiber, .protein, .sodium], confidence: .high)
    }
}
