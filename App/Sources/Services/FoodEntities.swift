import AppIntents
import CoreSpotlight
import Foundation
import SwiftData
import BinisoftKit
import NinaCore

// Nina's foods, saved meals and meals for Siri, Shortcuts and Spotlight – one family of entities:
// - `NinaFoodEntity`: every food, saved meal and recipe of the food library. Also in Spotlight
//   (Settings → Diary → Show Foods in Spotlight, this device): "Skyr" → Nina · 63 kcal per 100 g;
//   a tap opens its page in the log sheet (`OpenFoodIntent`). Only foods – never the diary.
// - `NinaSavedMealEntity`: the saved meals, for "Log Overnight Oats in Nina".
// - `NinaMealSlotEntity`: the meals of the day (Breakfast … Snacks, and your own), for "Lunch
//   eaten in Nina" and the optional "to dinner" of Log Food. Siri also hears the German names.

// MARK: - Foods

/// A food, saved meal or recipe (`id`: its `FoodRef`, "usda:09040", "food:<uuid>",
/// "recipe:<uuid>").
struct NinaFoodEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Food"
    static let defaultQuery = NinaFoodQuery()

    let id: String
    let name: String
    /// "63 kcal per 100 g · Milk & Yogurt".
    let detail: String
    /// The other language's name, aliases, the brand.
    let synonyms: [String]
    let emoji: String

    init(_ item: SpotlightFoods.Item) {
        id = item.id
        name = item.title
        detail = item.subtitle
        synonyms = item.synonyms
        emoji = item.emoji
    }

    var displayRepresentation: DisplayRepresentation {
        let names = synonyms.map { text -> LocalizedStringResource in "\(text)" }
        let title = emoji.isEmpty ? name : "\(emoji) \(name)"
        return DisplayRepresentation(title: "\(title)", subtitle: "\(detail)", image: nil, synonyms: names)
    }

    /// The entity of a library record, in the food language.
    static func make(_ record: FoodRecord, language: FoodLanguage) -> NinaFoodEntity {
        NinaFoodEntity(item(record, language: language))
    }

    /// What Spotlight and Siri show of a record ("🥛 Skyr", "63 kcal per 100 g · Milk & Yogurt").
    static func item(_ record: FoodRecord, language: FoodLanguage) -> SpotlightFoods.Item {
        SpotlightFoods.item(record, language: language,
                            emoji: FoodEmoji.emoji(for: [record.name, record.nameDE], category: record.category))
    }
}

struct NinaFoodQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [NinaFoodEntity.ID]) async throws -> [NinaFoodEntity] {
        let (library, language) = await NinaFoodQuery.library()
        return identifiers.compactMap { id in library.record(FoodRef(id)).map { NinaFoodEntity.make($0, language: language) } }
    }

    @MainActor
    func entities(matching string: String) async throws -> [NinaFoodEntity] {
        let (library, language) = await NinaFoodQuery.library()
        return library.search(string, limit: 25).map { NinaFoodEntity.make($0, language: language) }
    }

    @MainActor
    func suggestedEntities() async throws -> [NinaFoodEntity] {
        let (library, language) = await NinaFoodQuery.library()
        var seen = Set<FoodRef>()
        let records = (library.favorites + library.recents(limit: 20)).filter { seen.insert($0.ref).inserted }
        return records.prefix(30).map { NinaFoodEntity.make($0, language: language) }
    }

    /// The app's food library (built when a background launch left it out), else one built now.
    @MainActor
    static func library() async -> (FoodLibrary, FoodLanguage) {
        let store = NinaIntentContext.store
        let language = store.settings.language
        return (await NinaIntentContext.readyLibrary(store: store, language: language), language)
    }
}

// MARK: - Saved meals

/// A saved meal ("Overnight Oats", 420 kcal) for "Log Overnight Oats in Nina".
struct NinaSavedMealEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Saved Meal"
    static let defaultQuery = NinaSavedMealQuery()

    /// The meal's UUID.
    let id: String
    let name: String
    /// "420 kcal · 3 foods".
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(detail)")
    }
}

struct NinaSavedMealQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [NinaSavedMealEntity.ID]) async throws -> [NinaSavedMealEntity] {
        NinaSavedMealQuery.all().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [NinaSavedMealEntity] {
        let wanted = SearchText.normalize(string)
        return NinaSavedMealQuery.all().filter { SearchText.normalize($0.name).contains(wanted) }
    }

    @MainActor
    func suggestedEntities() async throws -> [NinaSavedMealEntity] {
        NinaSavedMealQuery.all()
    }

    /// Every saved meal, the ones used last first.
    @MainActor
    static func all() -> [NinaSavedMealEntity] {
        let meals = NinaIntentContext.store.recipes().filter { $0.deletedAt == nil && $0.recipeKind == .meal }
        return meals.sorted { ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast) }.map { meal in
            let count = (meal.items ?? []).count
            let foods = count == 1 ? "1 food" : "\(count) foods"
            return NinaSavedMealEntity(id: meal.uuid.uuidString, name: meal.displayName,
                                       detail: "\(NinaIntentContext.kcal(meal.record.nutrients.energy)) · \(foods)")
        }
    }
}

// MARK: - Meals of the day

/// A meal of the day ("Lunch") – Siri also hears "Mittagessen", "Jause" …
struct NinaMealSlotEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Meal"
    static let defaultQuery = NinaMealSlotQuery()

    let id: String
    let name: String
    let emoji: String

    var displayRepresentation: DisplayRepresentation {
        let names = NinaMealSlotEntity.synonyms(id: id, name: name).map { text -> LocalizedStringResource in "\(text)" }
        return DisplayRepresentation(title: "\(name)", subtitle: "\(emoji)", image: nil, synonyms: names)
    }

    /// Other words for the built-in meals (German and Austrian too).
    static func synonyms(id: String, name: String) -> [String] {
        switch id {
        case MealSlot.breakfast.id: return ["Breakfast", "Frühstück"]
        case MealSlot.lunch.id: return ["Lunch", "Mittagessen", "Mittag"]
        case MealSlot.dinner.id: return ["Dinner", "Supper", "Abendessen", "Abendbrot", "Nachtmahl"]
        case MealSlot.snack.id: return ["Snack", "Snacks", "Jause", "Zwischenmahlzeit"]
        default: return [name]
        }
    }
}

struct NinaMealSlotQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [NinaMealSlotEntity.ID]) async throws -> [NinaMealSlotEntity] {
        NinaMealSlotQuery.all().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [NinaMealSlotEntity] {
        let wanted = SearchText.normalize(string)
        return NinaMealSlotQuery.all().filter { meal in
            ([meal.name] + NinaMealSlotEntity.synonyms(id: meal.id, name: meal.name)).contains { SearchText.normalize($0) == wanted }
        }
    }

    @MainActor
    func suggestedEntities() async throws -> [NinaMealSlotEntity] {
        NinaMealSlotQuery.all()
    }

    @MainActor
    static func all() -> [NinaMealSlotEntity] {
        NinaIntentContext.store.settings.meals.map { NinaMealSlotEntity(id: $0.id, name: $0.name, emoji: $0.emoji) }
    }
}

// MARK: - Names Siri knows

/// Siri learns the meals of the day and the saved meals for the phrases that name one ("Lunch
/// eaten in Nina", "Log Overnight Oats in Nina"); told again only when their names change (the
/// plan's day types and checks: `CoachWidgetFeed.updateShortcutParameters`).
@MainActor
enum NinaShortcutNames {
    private static var key = ""

    static func update(app: AppModel) {
        guard !app.isSandbox, !app.launch.isDemo else { return }
        let meals = app.settings.meals.map { "\($0.id)=\($0.name)" }
        let saved = app.store.recipes().filter { $0.deletedAt == nil && $0.recipeKind == .meal }.map { "\($0.uuid)=\($0.displayName)" }
        let newKey = (meals + saved).joined(separator: "|")
        guard newKey != key else { return }
        key = newKey
        NinaShortcuts.updateAppShortcutParameters()
    }
}

// MARK: - Spotlight

/// Writes the foods to Spotlight on this device (`CSSearchableIndex`): after Nina came to the
/// front and its food library is built, and only when what Spotlight shows changed (a fingerprint
/// in a device-only file). Never on the watch, in the demo or on the practice page.
@MainActor
enum NinaSpotlight {
    /// Settings → Diary → Show Foods in Spotlight (this device; on by default).
    static let enabledKey = "nina.spotlight.foods"
    private static let file = DeviceOnlyFile<String>(name: "spotlight.json")
    private static var running: Task<Void, Never>?

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Indexes the foods again if they changed (a few seconds after Nina came to the front).
    static func update(app: AppModel) {
        guard !app.isSandbox, !app.launch.isDemo, !app.store.isInMemory, running == nil else { return }
        running = Task { @MainActor in
            defer { running = nil }
            try? await Task.sleep(for: .seconds(4))
            guard isOn else { return }
            await app.library.ready()
            let language = app.settings.language
            let records = app.library.records
            guard !records.isEmpty else { return }
            let items = records.map { NinaFoodEntity.item($0, language: language) }
            let fingerprint = SpotlightFoods.fingerprint(items)
            guard fingerprint != file.read() else { return }
            do {
                try await CSSearchableIndex.default().deleteAllSearchableItems()
                let entities = items.map(NinaFoodEntity.init)
                try await CSSearchableIndex.default().indexAppEntities(entities)
                file.write(fingerprint)
                AppLog.info("Spotlight: \(entities.count) foods indexed", category: "app")
            } catch {
                AppLog.warning("Spotlight: foods not indexed: \(error.localizedDescription)", category: "app")
            }
        }
    }

    /// The switch was turned off: Nina's foods leave Spotlight.
    static func removeAll() {
        file.write(nil)
        Task {
            do {
                try await CSSearchableIndex.default().deleteAllSearchableItems()
            } catch {
                AppLog.warning("Spotlight: foods not removed: \(error.localizedDescription)", category: "app")
            }
        }
    }
}
