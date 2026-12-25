import Foundation

// Round 10 (photo logging): what a photo from the food camera leads to. The camera (P2's app part)
// reads the codes in the still and its text on the device; this decides, in order:
//   1. a product's barcode or a QR code naming a product → look it up (own foods, then Open Food
//      Facts) – "No AI needed – here's the data";
//   2. a nina:// link that only shows something → its card ("A Nina link", where it goes, Open):
//      nothing opens before the tap (one to the camera itself counts as none);
//   3. a nutrition table (`NutritionLabelText`) → a food from the label – no AI either; without
//      one on the photo, a barcode nobody knows asks for a photo of the label (`labelPhoto`): the
//      food saved from it keeps the barcode, so the next scan finds it at once;
//   4. a code that isn't food and fills a good part of the picture → "This code isn't for food";
//   5. Nina looks at the photo (Ask Nina set up and the consent given) – or, when Ask Nina still
//      needs setting up, the way to set it up; "Use AI in Nina" off: no AI step at all;
//   6. search for the food by hand – always last.
// Each step after the first is the fallback when the one before finds nothing (a barcode Open
// Food Facts doesn't know → the label on the same photo, or a photo of it → Nina → search). Pure,
// tested.

/// The steps a still photo leads to, the first one first.
public struct PhotoRoute: Equatable, Sendable {
    /// Whether Nina can look at the photo on this device.
    public enum AIState: Equatable, Sendable {
        case ready
        /// "Use AI in Nina" is off: no AI, no nagging.
        case off
        /// Ask Nina on but not set up on this device.
        case needsKey, needsConsent, needsModel
        /// Not here (the tour's practice page, a device without Ask Nina).
        case unavailable
    }

    /// A code in the still and how much of the picture it covers (0…1).
    public struct Code: Equatable, Sendable {
        public var code: FoodCode
        public var area: Double

        public init(_ code: FoodCode, area: Double) {
            self.code = code
            self.area = area
        }
    }

    public enum Step: Equatable, Sendable {
        /// Look up this barcode (`BarcodeScan.variants`): own foods, then Open Food Facts.
        case product(String)
        /// This nina:// link's card: where it goes, and Open – it opens only with that tap.
        case link(NinaLink)
        /// A food from the label's values.
        case label(NutritionLabelText.Reading)
        /// Nobody knows this barcode (own foods, Open Food Facts) and the photo shows no label: a
        /// photo of the package's nutrition table next – the food saved from it keeps the barcode
        /// (`PhotoLogFlow(route:ignoring:labelFor:)`).
        case labelPhoto(String)
        /// Say what the code is, with a way on.
        case notFood(FoodCode)
        /// Send the photo to Nina (`AIPhotoLog`).
        case ai
        /// Ask Nina needs setting up first (Settings → AI).
        case setUpAI(AIState)
        /// Search for the food by hand.
        case search

        /// No AI is needed: the data comes from the barcode database or the label.
        public var needsNoAI: Bool {
            switch self {
            case .product, .label: true
            default: false
            }
        }
    }

    public var steps: [Step]

    public init(steps: [Step]) {
        self.steps = steps.isEmpty ? [.search] : steps
    }

    /// A code that isn't food counts when it covers at least this much of the picture (the
    /// person aimed at it); a small one in the background (a menu's QR code) doesn't stop Nina.
    public static let prominentArea = 0.02

    /// The steps for one still: its codes, the label read from its text (nil: none), and Ask
    /// Nina's state.
    public static func plan(codes: [Code], label: NutritionLabelText.Reading?, ai: AIState) -> PhotoRoute {
        var steps: [Step] = []
        let found = codes.map(\.code)
        if let product = found.lazy.compactMap(\.productCode).first {
            steps.append(.product(product))
            // Not known and no label on this photo: ask for one (it keeps the barcode).
            if label == nil { steps.append(.labelPhoto(product)) }
        } else if let link = found.lazy.compactMap({ code -> NinaLink? in
            if case .link(let link) = code, !isCamera(link) { return link }
            return nil
        }).first {
            steps.append(.link(link))
        }
        if let label { steps.append(.label(label)) }
        if steps.isEmpty, let other = FoodCode.best(codes.filter { $0.area >= prominentArea && $0.code.rank <= 1 }.map(\.code)) {
            steps.append(.notFood(other))
        }
        switch ai {
        case .ready: steps.append(.ai)
        case .needsKey, .needsConsent, .needsModel: steps.append(.setUpAI(ai))
        case .off, .unavailable: break
        }
        steps.append(.search)
        return PhotoRoute(steps: steps)
    }

    /// What to do first.
    public var first: Step { steps[0] }

    /// The photo goes to Nina at some step (the app prepares it only then).
    public var mayUseAI: Bool { steps.contains(.ai) }

    /// The steps after `step` – the fallback when it found nothing (a barcode Open Food Facts
    /// doesn't know, a label the person discards). Search when nothing is left.
    public func after(_ step: Step) -> PhotoRoute {
        guard let index = steps.firstIndex(of: step) else { return self }
        return PhotoRoute(steps: Array(steps[(index + 1)...]))
    }

    /// The next step that sends the photo to Nina, if any comes after the first ("Ask Nina
    /// instead" on a barcode's or label's card).
    public var offersNina: Bool { steps.dropFirst().contains(.ai) }

    // MARK: The live camera

    /// The code the live camera acts on at once, without a photo: a product (its lookup) or a
    /// link that only shows something (its card – opened only with a tap), the first of the best.
    /// Codes that aren't food only show their hint.
    public static func liveCode(_ codes: [FoodCode]) -> FoodCode? {
        let usable = codes.filter { code in
            if case .link(let link) = code { return !isCamera(link) }
            return true
        }
        guard let best = FoodCode.best(usable), best.rank >= 2 else { return nil }
        return best
    }

    /// A link to the camera itself (nina://photo, nina://scan): the person is already there, so
    /// it neither opens again nor stops Nina.
    public static func isCamera(_ link: NinaLink) -> Bool {
        switch link {
        case .photo, .scan: true
        default: false
        }
    }

    // MARK: Words

    /// The product card's headline: the data came from the barcode database, without AI.
    public static let noAINeeded = "No AI needed – here's the data"
    /// The label card's headline.
    public static let noAINeededLabel = "No AI needed – read from the label"

    /// The line for a step: "No AI needed – here's the data", "No AI needed – read from the
    /// label", "This code isn't for food", "Nina is looking at your meal…".
    public static func headline(_ step: Step) -> String {
        switch step {
        case .product: noAINeeded
        case .label: noAINeededLabel
        case .labelPhoto: "Nina doesn't know this barcode yet"
        case .link: "A Nina link"
        case .notFood(let code): code.liveHint
        case .ai: "Nina is looking at your meal…"
        case .setUpAI: "To read a meal photo, set up Ask Nina"
        case .search: "Search for the food instead"
        }
    }

    /// A second line where it helps: where a link goes (`NinaLink.inWords`; one that would change
    /// something says what it would do), what Settings → AI still needs, that a label's values are
    /// only as good as the photo, why a photo of the label helps.
    public static func detail(_ step: Step) -> String? {
        switch step {
        case .product: "Looked up by its barcode – your own foods first, then Open Food Facts. Check the values against the package."
        case .label(let reading):
            reading.warnings.first ?? (reading.confidence == .high ? "Read from the label on your photo." : NutritionLabelText.notes)
        case .labelPhoto:
            "Photograph the nutrition table on the package: the food you save from it keeps this barcode, so the next scan finds it at once."
        case .link(let link): link.inWords + "."
        case .notFood(let code): notFoodDetail(code)
        case .setUpAI(let state):
            switch state {
            case .needsKey: "Add your Anthropic key in Settings → AI, then Nina can read meal photos."
            case .needsConsent: "Nina needs your OK in Settings → AI before a photo is sent."
            case .needsModel: "Choose a model in Settings → AI, then Nina can read meal photos."
            default: nil
            }
        case .ai, .search: nil
        }
    }

    /// A code that isn't food: its own line; a link that would change something says first what
    /// it would do ("This link adds 250 ml of water."), then why it doesn't open from here.
    private static func notFoodDetail(_ code: FoodCode) -> String? {
        guard case .closedLink(let link) = code, let why = code.detail else { return code.detail }
        return "This link " + lowercasedFirst(link.inWords) + ". " + why
    }

    /// "Opens Today" → "opens Today" (only the first letter: names stay as they are).
    private static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.lowercased() + text.dropFirst()
    }
}
