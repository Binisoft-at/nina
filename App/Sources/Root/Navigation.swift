import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// iPhone/iPad tabs. `insights` is the tab titled "Progress" (Body | Nutrition).
enum AppTab: Hashable {
    case today, foods, plan, insights, search
}

/// iPhone/iPad: the Progress tab shows the body page or the nutrition insights.
enum ProgressPage: String, CaseIterable, Identifiable {
    case body, nutrition
    var id: String { rawValue }
    var title: String { self == .body ? "Body" : "Nutrition" }
}

/// Which tape set the measure sheet asks for: the weekly sites (waist), the full set, or one site
/// on its own (from that site's screen, or `nina://measure?mode=arm`).
enum MeasureMode: Hashable, CaseIterable, Identifiable {
    case weekly, full
    /// One site (with the other side too when both sides are measured).
    case site(BodySite)

    /// The sets the sheet offers to switch between (one site is opened from its own screen).
    static let allCases: [MeasureMode] = [.weekly, .full]

    /// "weekly", "full" or the site's key ("waist", "arm_l"): the deep-link value and sheet id.
    var rawValue: String {
        switch self {
        case .weekly: return "weekly"
        case .full: return "full"
        case .site(let site): return site.rawValue
        }
    }

    init?(rawValue: String) {
        switch rawValue {
        case "weekly": self = .weekly
        case "full": self = .full
        default:
            guard let site = BodySite(rawValue: rawValue) else { return nil }
            self = .site(site)
        }
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weekly: return "Weekly"
        case .full: return "Full Set"
        case .site(let site): return site.title
        }
    }

    /// The site of a single-site measurement.
    var site: BodySite? {
        if case .site(let site) = self { return site }
        return nil
    }

    /// The mode of a due item from the coach board (`BodyDueItem.Kind.full` → full, else weekly).
    init(_ item: BodyDueItem) {
        self = item.kind == .full ? .full : .weekly
    }
}

/// iPhone: the Foods tab shows foods or meals & recipes.
enum FoodsPage: String, CaseIterable, Identifiable {
    case foods, recipes
    var id: String { rawValue }
    var title: String { self == .foods ? "Foods" : "Meals & Recipes" }
}

/// The Mac sidebar's sections (iPhone and iPad use the tabs, `AppTab`). The raw value is what
/// RootView remembers between launches, so it never changes: `today` is the page titled "Today"
/// (the diary, like the iPhone's Today tab), `insights` the one titled "Nutrition" (the iPhone's
/// Progress → Nutrition).
enum SidebarItem: String, Hashable, CaseIterable, Identifiable {
    case search, today, foods, recipes, plan, insights, body, trash
    /// Ask Nina (round 8): the AI chat, shown while "Use AI in Nina" is on.
    case ask

    var id: Self { self }

    var title: String {
        switch self {
        case .search: "Search"
        case .today: "Today"
        case .foods: "Foods"
        case .recipes: "Meals & Recipes"
        case .plan: "Plan"
        case .insights: "Nutrition"
        case .body: "Body"
        case .trash: "Recently Deleted"
        case .ask: "Ask Nina"
        }
    }

    var symbol: String {
        switch self {
        case .search: "magnifyingglass"
        case .today: "fork.knife"
        case .foods: "carrot"
        case .recipes: "frying.pan"
        case .plan: "calendar.badge.clock"
        case .insights: "chart.bar.xaxis"
        case .body: "figure"
        case .trash: "trash"
        case .ask: "sparkles"
        }
    }
}

/// How the food search was opened: to log on a day, or to pick an ingredient for a meal or recipe.
enum FoodPickMode {
    case log(day: DayKey, meal: String?)
    case pick((RecipeLine) -> Void)

    var isLogging: Bool {
        if case .log = self { return true }
        return false
    }
}

/// Every sheet the app can show. One place, so any screen (and the tour) can open any sheet.
enum AppSheet: Identifiable {
    case create
    case addFood(day: DayKey, meal: String?)
    case quickCalories(day: DayKey, meal: String?)
    case editEntry(LogEntry)
    case food(FoodRecord)
    case newFood(FoodDraft?)
    case editFood(Food)
    /// "Customize…" on a built-in food: the editor with its values; the own version is made on Save.
    case customizeFood(FoodRecord)
    case recipe(Recipe?, kind: RecipeKind)
    case saveAsMeal([LogEntry])
    /// "Adjust & Log…" of a saved meal, or "Edit Meal…" of a logged one (`MealAdjustSheet`).
    case mealAdjust(MealAdjustSession)
    case planRule(PlanRule?, recipe: Recipe?)
    /// The weigh-in sheet (`WeighInSheet`): nil logs a new weigh-in.
    case weight(WeightEntry?)
    /// Tape measurements (`MeasureSheet`): nil records a new set.
    case measure(MeasureMode, BodyMeasurement?)
    /// A body-fat assessment (`AssessmentSheet`): nil records a new one.
    case assessment(BodyMeasurement?)
    /// The weekly check-in of the week starting on this Monday (`CheckInSheet`).
    case checkIn(DayKey)
    /// A phase of the plan (`PhaseSheet`): nil adds a new phase.
    case phase(String?)
    /// The review of a phase at its checkpoint or a ceiling (`PhaseReviewSheet`).
    case phaseReview(String)
    /// The plan editor ("My Plan", `PlanEditorView`).
    case plan
    /// The plan editor opened on its Long-Term Goal page (the body page's "Add a Goal…").
    case planGoal
    /// Progress photos: a photo session or Compare (`BodyPhotoSheetContent`, BodyPhotosCard.swift).
    case photos(BodyPhotoSheet)
    case water(DayKey)
    case scanBarcode(day: DayKey, meal: String?)
    case dayNutrition(DayKey)
    case copyEntries([LogEntry])
    case goals
    /// The guided goal setup (GoalSetupFlow.swift), on `start` or its first open step.
    case goalSetup(start: GoalSetupFlowModel.Page?)
    case importData(ImportKind?)
    /// Import CSV (`ImportView(quick:)`): paste or choose a file, its preview, Import. With a file:
    /// text found on the clipboard, read in at once (`AppModel.checkClipboardForImport`).
    case quickImport(ImportLoadedFile?)
    /// The AI package (`AIPackageView`): photos and notes for another AI, and its answer back.
    case aiPackage
    /// Ask Nina, the AI chat (`AIChatSheet`; the Mac shows it as a sidebar page instead).
    case aiChat
    /// Settings → AI on its own (the chat's "Open Settings → AI", `-DemoScreen aisettings`).
    case aiSettings
    case settings
    /// Siri & Shortcuts on its own (`SiriShortcutsView`; `-DemoScreen siri`, Settings pushes it).
    case siriShortcuts
    /// Settings → Reminders on its own (`-DemoScreen reminders`: the water reminders).
    case reminders
    case trash
    /// Screenshot-only pages (`-DemoScreen gallery…`, `widgets`): the design system's gallery and
    /// the widget faces (`DemoPageSheet`, ComponentGallery.swift).
    case demo(DemoPage)
    /// Every nutrient marker (`MarkersPage`), opened on one marker when given.
    case markers(NutrientMarkers.MarkerID?)
    /// Where the markers' reference values come from (`MarkerSourcesSheet`).
    case markerSources
    /// The nutrition patterns (`PatternsPage`), opened on one pattern (its id) when given.
    case patterns(String?)
    /// The "Your day" detail of a day (`DaySummaryDetailView`).
    case daySummary(DayKey)
    /// Round 10: Nina's suggestion before anything is added (`LogReviewSheet`, the quick log job's id).
    case logReview(UUID)
    /// Round 10: one day's nutrition score (`NutritionScoreSheet`, `nina://score`).
    case nutritionScore(day: DayKey)
    /// Round 10: the food camera for a day and meal (`PhotoLogSheet`; nil meal: the meal of the hour).
    case photoLog(day: DayKey, meal: String?)
    /// Round 10: a check-in with Nina (`CallSheet`; iPhone and iPad – the Mac opens Log Food instead).
    /// `reason`: why it rang (`nina://call?reason=evening`), nil from the app's own buttons.
    case call(reason: String?)
    /// Settings → Check-ins with Nina on its own (`-DemoScreen call-settings`; iPhone and iPad).
    case callSettings

    var id: String {
        switch self {
        case .create: "create"
        case .addFood(let day, let meal): "add-\(day)-\(meal ?? "")"
        case .quickCalories(let day, _): "quick-\(day)"
        case .editEntry(let entry): "entry-" + entry.uuid.uuidString
        case .food(let record): "food-" + record.ref.rawValue
        case .newFood: "new-food"
        case .editFood(let food): "edit-food-" + food.uuid.uuidString
        case .customizeFood(let record): "customize-food-" + record.ref.rawValue
        case .recipe(let recipe, let kind): "recipe-\(recipe?.uuid.uuidString ?? "new")-\(kind.rawValue)"
        case .saveAsMeal: "save-as-meal"
        case .mealAdjust(let session): "meal-adjust-" + session.id.uuidString
        case .planRule(let rule, _): "plan-" + (rule?.uuid.uuidString ?? "new")
        case .weight(let entry): "weight-" + (entry?.uuid.uuidString ?? "new")
        case .measure(let mode, let record): "measure-\(mode.rawValue)-" + (record?.uuid.uuidString ?? "new")
        case .assessment(let record): "assessment-" + (record?.uuid.uuidString ?? "new")
        case .checkIn(let week): "checkin-\(week)"
        case .phase(let id): "phase-" + (id ?? "new")
        case .phaseReview(let id): "phase-review-" + id
        case .plan: "coach-plan"
        case .planGoal: "coach-plan-goal"
        case .photos(let sheet): "photos-" + sheet.id
        case .water(let day): "water-\(day)"
        case .scanBarcode: "scan"
        case .dayNutrition(let day): "nutrition-\(day)"
        case .copyEntries: "copy-entries"
        case .goals: "goals"
        case .goalSetup: "goal-setup"
        case .importData: "import"
        case .quickImport: "quick-import"
        case .aiPackage: "ai-package"
        case .aiChat: "ai-chat"
        case .aiSettings: "ai-settings"
        case .settings: "settings"
        case .siriShortcuts: "siri-shortcuts"
        case .reminders: "reminders"
        case .trash: "trash"
        case .demo(let page): "demo-" + page.id
        case .markers(let id): "markers-" + (id?.rawValue ?? "all")
        case .markerSources: "marker-sources"
        case .patterns(let id): "patterns-" + (id ?? "all")
        case .daySummary(let day): "day-summary-" + day.rawValue
        case .logReview(let id): "log-review-" + id.uuidString
        case .nutritionScore(let day): "nutrition-score-" + day.rawValue
        case .photoLog(let day, let meal): "photo-log-\(day.rawValue)-\(meal ?? "")"
        case .call: "call"
        case .callSettings: "call-settings"
        }
    }
}

struct TourRequest: Identifiable {
    let id = UUID()
    let steps: [TourStep<NinaTourSnapshot>]
}
