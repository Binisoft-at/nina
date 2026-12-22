#if os(iOS)
import WidgetKit
import SwiftUI
import AppIntents
import NinaCore

// The Quick Log widget and the Log a Favorite control (round 7): favourites, saved meals and the
// foods logged most, logged with one tap into the meal of the hour – without opening Nina (the
// app writes it, with Undo on the widget and a toast in the app). The person can pick the tiles;
// without a pick the widget shows the list's first ones. The list is the app's
// (`QuickLogList`, `WidgetBridge.quickLogList`); faces in Shared/UI/WidgetFaces+QuickLog.swift.

/// A favourite, saved meal or often-logged food, as the pickers list it.
struct QuickLogItemEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Food"
    static let defaultQuery = QuickLogItemQuery()

    let id: String
    let name: String
    let emoji: String
    /// "180 kcal · 1 cup"; "Opens Nina" for a food not eaten lately.
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        let title = [emoji, name].filter { !$0.isEmpty }.joined(separator: " ")
        return DisplayRepresentation(title: "\(title)", subtitle: "\(detail)")
    }

    init(_ item: QuickLogList.Item) {
        id = item.id
        name = item.name
        emoji = item.emoji
        var parts: [String] = []
        if let energy = item.energy { parts.append(Fmt.energy(energy)) }
        if let amount = item.amount { parts.append(amount) }
        if !item.canLog { parts = ["Opens Nina"] }
        detail = parts.joined(separator: " · ")
    }
}

/// The app's list (nothing to pick before the app wrote it).
struct QuickLogItemQuery: EntityQuery {
    func entities(for identifiers: [QuickLogItemEntity.ID]) async throws -> [QuickLogItemEntity] {
        items().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [QuickLogItemEntity] {
        items()
    }

    private func items() -> [QuickLogItemEntity] {
        (WidgetBridge.quickLogList()?.items ?? []).map { QuickLogItemEntity($0) }
    }
}

// MARK: - Widget

/// The widget's setting: the tiles, in order (none: the list's first ones).
struct QuickLogWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Quick Log"
    static let description: IntentDescription? = IntentDescription("Pick the foods and saved meals to log with one tap. Without a pick: your favorites first.")

    @Parameter(title: "Foods")
    var items: [QuickLogItemEntity]?

    init() {}

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct QuickLogEntry: TimelineEntry {
    let date: Date
    let items: [QuickLogList.Item]
    /// The meal a tap logs to then (the meal of the hour).
    let meal: MealSlot?
    var undo: WidgetUndoOffer? = nil
    /// The app hasn't written the list yet.
    var isEmpty = false
}

struct QuickLogProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuickLogEntry {
        QuickLogEntry(date: Date(), items: QuickLogList.placeholder.items, meal: MealSlot.defaults.first)
    }

    func snapshot(for configuration: QuickLogWidgetIntent, in context: Context) async -> QuickLogEntry {
        let now = Date()
        guard !context.isPreview else { return placeholder(in: context) }
        return makeEntries(for: configuration, family: context.family, now: now).first ?? placeholder(in: context)
    }

    /// Redraws at each hour (the meal of the hour moves on) and when an Undo ends; the app reloads
    /// it when the list changes and after a tap.
    func timeline(for configuration: QuickLogWidgetIntent, in context: Context) async -> Timeline<QuickLogEntry> {
        let now = Date()
        let shown = makeEntries(for: configuration, family: context.family, now: now)
        let reload = Calendar.current.date(byAdding: .hour, value: 12, to: now) ?? now.addingTimeInterval(12 * 3600)
        return Timeline(entries: shown, policy: .after(reload))
    }

    private func makeEntries(for configuration: QuickLogWidgetIntent, family: WidgetFamily, now: Date) -> [QuickLogEntry] {
        let list = WidgetBridge.quickLogList()
        let data = TodayWidgetData.read(now: now)
        let capacity = QuickLogFace.capacity(WidgetFaceFamily(family))
        let picked = (configuration.items ?? []).compactMap { list?.item($0.id) }
        let items = picked.isEmpty ? (list?.defaultItems(count: capacity) ?? []) : Array(picked.prefix(capacity))
        var dates = [now]
        let calendar = Calendar.current
        if let hour = calendar.dateInterval(of: .hour, for: now)?.end {
            for step in 0..<12 {
                if let date = calendar.date(byAdding: .hour, value: step, to: hour) { dates.append(date) }
            }
        }
        let undo = WidgetUndoOffer.current(at: now, day: data.snapshot.day, pending: data.pending, last: data.last)
        if let undo { dates.append(undo.until) }
        return dates.sorted().map { (date: Date) -> QuickLogEntry in
            let shown = data.snapshot.current(now: date)
            return QuickLogEntry(date: date, items: items, meal: shown.mealOfTheHour(at: date),
                                 undo: WidgetUndoOffer.current(at: date, day: shown.day, pending: data.pending, last: data.last),
                                 isEmpty: list == nil)
        }
    }
}

struct QuickLogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.quickLog, intent: QuickLogWidgetIntent.self, provider: QuickLogProvider()) { entry in
            QuickLogWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Quick Log")
        .description("Your favorites and saved meals – one tap logs them to the meal of the hour, without opening Nina.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct QuickLogWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: QuickLogEntry

    var body: some View {
        QuickLogFace(items: entry.items, meal: entry.meal, family: WidgetFaceFamily(family), mode: WidgetFaceMode(renderingMode),
                     undo: entry.undo, isEmpty: entry.isEmpty)
            .widgetURL(WidgetFace.ninaURL(.add(meal: entry.meal?.id, day: nil, text: nil)))
    }
}

// MARK: - Control

/// What the control can log in one tap (a saved meal, or a food eaten in the last four weeks).
struct FavoriteItemEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Food"
    static let defaultQuery = FavoriteItemQuery()

    let id: String
    let name: String
    let emoji: String
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        let title = [emoji, name].filter { !$0.isEmpty }.joined(separator: " ")
        return DisplayRepresentation(title: "\(title)", subtitle: "\(detail)")
    }

    init(_ item: QuickLogList.Item) {
        let shown = QuickLogItemEntity(item)
        id = shown.id
        name = shown.name
        emoji = shown.emoji
        detail = shown.detail
    }
}

/// The app's list, the items one tap logs.
struct FavoriteItemQuery: EntityQuery {
    func entities(for identifiers: [FavoriteItemEntity.ID]) async throws -> [FavoriteItemEntity] {
        items().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [FavoriteItemEntity] {
        items()
    }

    private func items() -> [FavoriteItemEntity] {
        (WidgetBridge.quickLogList()?.items ?? []).filter(\.canLog).map { FavoriteItemEntity($0) }
    }
}

/// The control's setting: which food it logs.
struct FavoriteControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Log a Favorite"
    static let description: IntentDescription? = IntentDescription("Pick the favorite or saved meal this control logs.")

    @Parameter(title: "Food")
    var item: FavoriteItemEntity?

    init() {}

    func perform() async throws -> some IntentResult {
        .result()
    }
}

/// What the control logs now: the item and the meal of the hour.
struct FavoriteControlValue: Sendable {
    let title: String
    let symbol: String
    let item: TodaySnapshot.QuickItem
    let meal: String
}

struct FavoriteControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: FavoriteControlConfiguration) -> FavoriteControlValue {
        value(for: configuration.item.map { (entity: FavoriteItemEntity) -> QuickLogList.Item in
            QuickLogList.Item(id: entity.id, name: entity.name, emoji: entity.emoji, energy: nil, source: .favorite, canLog: false)
        }, meal: "snack")
    }

    func currentValue(configuration: FavoriteControlConfiguration) async throws -> FavoriteControlValue {
        let now = Date()
        let snapshot = WidgetBridge.read()?.current(now: now)
        let meal = snapshot?.mealOfTheHour(at: now)?.id
            ?? MealSlot.suggested(atMinutes: ClockTime.minutes(of: now), in: MealSlot.defaults, logged: []).id
        let item = configuration.item.flatMap { WidgetBridge.quickLogList()?.item($0.id) }
        return value(for: item, meal: meal)
    }

    /// The item to log (an empty one – nothing happens – before a pick, or for an item that is
    /// gone or can't be logged in one tap).
    private func value(for item: QuickLogList.Item?, meal: String) -> FavoriteControlValue {
        guard let item else {
            return FavoriteControlValue(title: "Log a Favorite", symbol: "star",
                                        item: TodaySnapshot.QuickItem(id: "", name: "", emoji: "", energy: 0, link: ""), meal: meal)
        }
        let quick = item.canLog
            ? item.quickItem(meal: meal)
            : TodaySnapshot.QuickItem(id: "", name: item.name, emoji: item.emoji, energy: 0, link: "")
        return FavoriteControlValue(title: item.name, symbol: item.isSavedMeal ? "fork.knife.circle" : "star.fill", item: quick, meal: meal)
    }
}

/// "⭐️ Skyr": logs one favourite to the meal of the hour from Control Center or the Action button.
struct NinaFavoriteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: WidgetKinds.favoriteControl, provider: FavoriteControlProvider()) { (value: FavoriteControlValue) in
            ControlWidgetButton(action: NinaControlLogItemIntent(value.item, meal: value.meal)) {
                Label(value.title, systemImage: value.symbol)
            }
        }
        .displayName("Log a Favorite")
        .description("Logs a favorite food or saved meal to the meal of the hour without opening Nina.")
        .promptsForUserConfiguration()
    }
}
#endif
