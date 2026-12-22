import SwiftUI
import BinisoftKit
import NinaCore

// What Insights' Nutrient markers and Patterns cards and their pages show (NinaCore
// `NutrientMarkers`, `NutritionPatterns`): the last 8 weeks of the diary read once – off the main
// thread (`NutritionRead`) – per change of the diary, the day or Apple Health's weights, and shared
// by the two cards and the pages (`NutritionInsightsCache`), so Insights reads it once, not twice.

struct NutritionInsights: Sendable {
    /// Every marker, in `NutrientMarkers.MarkerID` order.
    var markers: [NutrientMarkers.Marker]
    var patterns: NutritionPatterns.Result
    var person: NutrientMarkers.Person
    /// The last finished day (yesterday): the averages and the patterns end on it.
    var through: DayKey

    /// The card's six.
    var top: [NutrientMarkers.Marker] { NutrientMarkers.top(markers) }
    /// Out of range but not on the card (at most 4 of those are), so the card can point to them.
    var hiddenOutOfRange: Int { NutrientMarkers.hiddenOutOfRange(markers) }

    /// Markers with enough data to say something.
    var known: [NutrientMarkers.Marker] { markers.filter { $0.status != .notEnoughData } }

    func marker(_ id: NutrientMarkers.MarkerID) -> NutrientMarkers.Marker? { markers.first { $0.id == id } }

    func pattern(_ id: String) -> NutritionPatterns.Pattern? { patterns.all.first { $0.id == id } }

    /// What a view's `.task(id:)` reloads on: a change of the diary, a new day, Health's weights.
    @MainActor
    static func key(_ app: AppModel) -> String {
        "\(app.dataVersion)-\(app.today.rawValue)-\(app.health.weightsVersion)"
    }

    /// The markers and patterns for now (read once per `key`, then shared).
    @MainActor
    static func load(app: AppModel) async -> NutritionInsights {
        await NutritionInsightsCache.shared.value(app: app)
    }

    /// For Ask Nina: the same, but with Apple Health's weigh-ins (protein per kg) only when
    /// `includeHealth` – "Share Apple Health values" – is on; otherwise read again without them.
    @MainActor
    static func load(app: AppModel, includeHealth: Bool) async -> NutritionInsights {
        let health = app.healthWeightReadings
        if includeHealth || health.isEmpty { return await load(app: app) }
        return await read(app: app, health: [])
    }

    /// Reads the 8 weeks through today and works everything out. The person's weight is the latest
    /// typed weigh-in, or a newer one from Apple Health (`health`: read live, never stored).
    @MainActor
    fileprivate static func read(app: AppModel, health: [WeightSignal.Reading]) async -> NutritionInsights {
        let today = app.today
        let end = today.adding(days: -1)
        let start = end.adding(days: -(NutritionPatterns.windowDays - 1))
        let raw: NutritionRead.Raw
        if app.isSandbox || app.launch.isDemo {
            // In-memory stores (the demo, the tour's practice page): read on the main context.
            raw = NutritionRead.raw(context: app.container.mainContext, from: start, through: today)
        } else {
            raw = await NutritionRead.raw(container: app.container, from: start, through: today)
        }
        let store = app.store
        let settings = app.settings
        let days = store.nutritionDays(raw, from: start, through: today, settings: settings)
        let person = store.markerPerson(health: health,
                                        proteinTarget: store.markerProteinTarget(through: end, settings: settings))
        let calendar = store.calendar
        return NutritionInsights(markers: NutrientMarkers.markers(days, through: end, current: today, person: person, calendar: calendar),
                                 patterns: NutritionPatterns.find(days, through: end, calendar: calendar), person: person, through: end)
    }
}

/// One read per key, shared: the cards and pages that ask at the same time wait for the same read.
@MainActor
final class NutritionInsightsCache {
    static let shared = NutritionInsightsCache()

    private var key = ""
    private var task: Task<NutritionInsights, Never>?

    func value(app: AppModel) async -> NutritionInsights {
        // The tour's practice page has an app model (and a diary) of its own.
        let key = NutritionInsights.key(app) + "-" + String(describing: ObjectIdentifier(app))
        if let task, key == self.key {
            return await task.value
        }
        let read = Task { await NutritionInsights.read(app: app, health: app.healthWeightReadings) }
        self.key = key
        task = read
        return await read.value
    }
}

// MARK: - Looks

extension NutrientMarkers.Status {
    /// The status pill's tone: low and high warm (never red: these are food-log averages), in
    /// range green, information and not enough data neutral.
    var tone: NinaTone {
        switch self {
        case .low, .high: .outside
        case .inRange: .onTrack
        case .info, .notEnoughData: .neutral
        }
    }

    /// The pill's symbol, so the state reads without colour.
    var symbol: String {
        switch self {
        case .low: "arrow.down.right"
        case .high: "arrow.up.right"
        case .inRange: "checkmark.circle.fill"
        case .info: "info.circle"
        case .notEnoughData: "hourglass"
        }
    }

    var pill: StatusPill { StatusPill(tone: tone, text: title, symbol: symbol) }
}

extension NutrientMarkers.Marker {
    /// The nutrient's own colour for the bar's dot (salt's grey for salt).
    var color: Color { id == .salt ? NinaColor.salt : NutrientStyle.color(id.nutrient) }

    /// "18 g a day", "13 % of calories", "1.6 l a day"; "–" without a value.
    var perDayText: String {
        guard let text = valueText, status != .notEnoughData else { return "–" }
        return unit == .percentOfEnergy ? "\(text) of calories" : "\(text) a day"
    }

    /// For VoiceOver: "Fiber, 18 g a day, low. Aim for at least 25 g."
    var spokenText: String {
        guard status != .notEnoughData else { return "\(name), not enough data. \(explanation)" }
        let range = rangeText
        return "\(name), \(perDayText), \(status.title.lowercased())." + (range.isEmpty ? "" : " Reference: \(range).")
    }
}
