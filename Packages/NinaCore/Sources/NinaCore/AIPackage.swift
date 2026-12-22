import Foundation
import BinisoftKitCore

// The AI package: photos of labels, foods, recipes and usual meals plus the person's notes go
// into one zip with a README that tells a chat AI exactly what to do, and with what Nina already
// has (own foods, meals & recipes, the built-in foods, goals & meal times), so the AI reuses names
// instead of making duplicates. The AI answers with one CSV file (foods, then meals & recipes)
// that Nina's import reads like any other answer. The photos and notes stay on the device
// (Application Support/AI Package: the JPEGs and one JSON list) – not synced, not in backups.
// This file is the layout and the lists; the README is in AIPackage+README.swift, the zip writer
// in ZipWriter.swift.

/// What a photo or a note is, so the AI knows what to make of it.
public enum AIPackageKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case food, label, recipe, meal

    public var id: String { rawValue }

    /// "Food", "Package label", "Recipe", "Usual meal".
    public var title: String {
        switch self {
        case .food: "Food"
        case .label: "Package label"
        case .recipe: "Recipe"
        case .meal: "Usual meal"
        }
    }

    /// The kind in items.csv and the README: "food", "package label", "recipe", "usual meal".
    public var fileValue: String { title.lowercased() }

    /// A new photo is usually a label; a new note usually a meal eaten again and again.
    public static let photoDefault = AIPackageKind.label
    public static let noteDefault = AIPackageKind.meal
}

/// One photo (with its kind and note) or one note on its own.
public struct AIPackageItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: AIPackageKind
    /// The person's words: what it is, amounts ("every day: 50 g oats, 150 g Greek yoghurt").
    public var note: String
    public var added: Date
    /// A photo is stored as `<id>.jpg` (and `<id>-thumb.jpg`); false for a note on its own.
    public var hasPhoto: Bool
    /// The photo's size in bytes (0 for a note).
    public var bytes: Int
    /// When it last went into a package (the zip was made); nil before.
    public var sent: Date?

    public init(id: UUID = UUID(), kind: AIPackageKind, note: String = "", added: Date, hasPhoto: Bool, bytes: Int = 0,
                sent: Date? = nil) {
        self.id = id
        self.kind = kind
        self.note = note
        self.added = added
        self.hasPhoto = hasPhoto
        self.bytes = bytes
        self.sent = sent
    }

    private enum CodingKeys: String, CodingKey { case id, kind, note, added, hasPhoto, bytes, sent }

    /// Missing fields get their defaults; an unknown kind becomes the default of its sort.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        hasPhoto = try container.decodeIfPresent(Bool.self, forKey: .hasPhoto) ?? false
        let raw = try container.decodeIfPresent(String.self, forKey: .kind) ?? ""
        kind = AIPackageKind(rawValue: raw) ?? (hasPhoto ? AIPackageKind.photoDefault : AIPackageKind.noteDefault)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        added = try container.decodeIfPresent(Date.self, forKey: .added) ?? Date(timeIntervalSinceReferenceDate: 0)
        bytes = try container.decodeIfPresent(Int.self, forKey: .bytes) ?? 0
        sent = try container.decodeIfPresent(Date.self, forKey: .sent)
    }
}

/// The device-only list (`items.json` next to the photos). A damaged entry is left out, never
/// the whole list.
public struct AIPackageList: Codable, Equatable, Sendable {
    public var version: Int
    public var items: [AIPackageItem]
    /// What the AI should do (round 8); nil before anything was asked.
    public var request: AIPackageRequest?

    public init(items: [AIPackageItem], request: AIPackageRequest? = nil) {
        version = 1
        self.items = items
        self.request = request
    }

    private enum CodingKeys: String, CodingKey { case version, items, request }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        // A damaged request never costs the photos.
        request = try? container.decodeIfPresent(AIPackageRequest.self, forKey: .request)
        var list = try container.nestedUnkeyedContainer(forKey: .items)
        var items: [AIPackageItem] = []
        while !list.isAtEnd {
            if let item = try? list.decode(AIPackageItem.self) {
                if !items.contains(where: { $0.id == item.id }) { items.append(item) }
            } else {
                _ = try? list.decode(AIPackageDiscarded.self)
            }
        }
        self.items = items
    }

    /// The stored list; empty when there is none or it can't be read.
    public static func decode(_ data: Data?) -> AIPackageList {
        guard let data, let list = try? JSONDecoder().decode(AIPackageList.self, from: data) else { return AIPackageList(items: []) }
        return list
    }

    public func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }
}

/// Consumes one list element of any shape.
private struct AIPackageDiscarded: Decodable {
    init(from decoder: Decoder) throws {}
}

/// Items taken out of the list, with where they were (for Undo).
public struct AIPackageRemoval: Equatable, Sendable {
    public var items: [AIPackageItem]
    /// Each item's index in the list before the removal (ascending).
    public var positions: [Int]

    public var isEmpty: Bool { items.isEmpty }
    public var photos: Int { items.filter(\.hasPhoto).count }
    public var notes: Int { items.count - photos }
}

public enum AIPackage {
    // MARK: Files on the device

    /// Application Support/AI Package.
    public static let folderName = "AI Package"
    public static let listFile = "items.json"
    /// Photos keep their full size (`keeping`): a JPEG that is already upright keeps its own bytes,
    /// anything else is saved upright as a JPEG at this quality – never smaller. Location and camera
    /// details always go. The list shows a small thumbnail.
    public static let photoQuality = 0.95
    public static let thumbnailPixels = 240
    public static let thumbnailQuality = 0.7

    /// How a photo is kept in the package.
    public enum PhotoKeeping: Equatable, Sendable {
        /// The JPEG's own bytes, only without location and camera details: nothing re-encoded.
        case ownBytes
        /// The whole picture, upright, as a JPEG at `photoQuality` (HEIC, PNG, a turned JPEG …):
        /// the AI reads JPEGs everywhere, HEIC not always, and a turned photo would arrive sideways.
        case fullSizeJPEG
    }

    /// `typeIdentifier` is the image's type ("public.jpeg", "public.heic" …), `orientation` its EXIF
    /// orientation (1 or none = upright).
    public static func keeping(typeIdentifier: String?, orientation: Int?) -> PhotoKeeping {
        guard typeIdentifier?.lowercased() == "public.jpeg", (orientation ?? 1) == 1 else { return .fullSizeJPEG }
        return .ownBytes
    }

    public static func photoFile(_ id: UUID) -> String { id.uuidString + ".jpg" }
    public static func thumbnailFile(_ id: UUID) -> String { id.uuidString + "-thumb.jpg" }

    /// Files in the folder that no item uses any more (removed photos, once their Undo is gone):
    /// everything but the list and the photos and thumbnails of `items`.
    public static func leftovers(files: [String], items: [AIPackageItem]) -> [String] {
        var kept: Set<String> = [listFile]
        for item in items where item.hasPhoto {
            kept.insert(photoFile(item.id))
            kept.insert(thumbnailFile(item.id))
        }
        return files.filter { !kept.contains($0) && !$0.hasPrefix(".") }.sorted()
    }

    // MARK: Changing the list

    /// Takes the items out; the removal puts them back where they were (`restore`).
    public static func remove(_ ids: Set<UUID>, from items: inout [AIPackageItem]) -> AIPackageRemoval {
        var removal = AIPackageRemoval(items: [], positions: [])
        for (index, item) in items.enumerated() where ids.contains(item.id) {
            removal.items.append(item)
            removal.positions.append(index)
        }
        items.removeAll { ids.contains($0.id) }
        return removal
    }

    /// Undo of `remove`: each item back at its old place (one that is there again stays once).
    public static func restore(_ removal: AIPackageRemoval, into items: inout [AIPackageItem]) {
        for (item, position) in zip(removal.items, removal.positions) where !items.contains(where: { $0.id == item.id }) {
            items.insert(item, at: min(position, items.count))
        }
    }

    // MARK: The package

    /// What Nina already has, as the exports write it, plus the built-in foods (`catalogCSV`).
    public struct Inventory: Equatable, Sendable {
        public var myFoods: String
        public var mealsAndRecipes: String
        public var builtInFoods: String
        public var settings: String

        public init(myFoods: String, mealsAndRecipes: String, builtInFoods: String, settings: String) {
            self.myFoods = myFoods
            self.mealsAndRecipes = mealsAndRecipes
            self.builtInFoods = builtInFoods
            self.settings = settings
        }
    }

    /// A file of the zip: text, or the stored photo of an item (read when the zip is written).
    public enum Content: Equatable, Sendable {
        case text(String)
        case photo(UUID)
    }

    public struct Entry: Equatable, Sendable {
        public let path: String
        public let content: Content
    }

    public static let readmePath = "README-for-AI.md"
    public static let itemsPath = "items.csv"
    public static let myFoodsPath = "inventory/my-foods.csv"
    public static let mealsPath = "inventory/meals-and-recipes.csv"
    public static let builtInPath = "inventory/built-in-foods.csv"
    public static let settingsPath = "inventory/settings.csv"
    /// The file the README asks the AI to answer with.
    public static let answerFileName = "nina-import.csv"

    /// Every file of the zip, in order: the README, items.csv, the photos (photos/01.jpg … in the
    /// list's order), then inventory/.
    /// With `planning` (a request, round 8) also days/days.csv and days/diary.csv after the photos;
    /// without photos or notes there is no items.csv.
    public static func entries(items: [AIPackageItem], inventory: Inventory, appName: String, created: Date,
                               timeZone: TimeZone = .current, planning: Planning? = nil) -> [Entry] {
        let paths = photoPaths(items)
        let info = ReadmeInfo(appName: appName, created: created, timeZone: timeZone,
                              photos: paths.count, notes: items.count - paths.count,
                              myFoods: rowCount(inventory.myFoods), mealsAndRecipes: recipeCount(inventory.mealsAndRecipes),
                              builtInFoods: rowCount(inventory.builtInFoods), planning: planning)
        var entries = [Entry(path: readmePath, content: .text(readme(info)))]
        if !items.isEmpty || planning == nil {
            entries.append(Entry(path: itemsPath, content: .text(itemsCSV(items, photoPaths: paths, timeZone: timeZone))))
        }
        for item in items where item.hasPhoto {
            if let path = paths[item.id] { entries.append(Entry(path: path, content: .photo(item.id))) }
        }
        if let planning {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            entries.append(Entry(path: daysPath, content: .text(daysCSV(planning, calendar: calendar))))
            entries.append(Entry(path: diaryPath, content: .text(diaryCSV(planning))))
        }
        entries += [
            Entry(path: myFoodsPath, content: .text(inventory.myFoods)),
            Entry(path: mealsPath, content: .text(inventory.mealsAndRecipes)),
            Entry(path: builtInPath, content: .text(inventory.builtInFoods)),
            Entry(path: settingsPath, content: .text(inventory.settings)),
        ]
        return entries
    }

    /// "photos/01.jpg", "photos/02.jpg" … for the items with a photo, in the list's order.
    public static func photoPaths(_ items: [AIPackageItem]) -> [UUID: String] {
        var paths: [UUID: String] = [:]
        var number = 0
        for item in items where item.hasPhoto {
            number += 1
            paths[item.id] = "photos/" + (number < 10 ? "0\(number)" : "\(number)") + ".jpg"
        }
        return paths
    }

    /// One row per item: file (the photo's path in the zip, empty for a note), kind, note, added.
    public static func itemsCSV(_ items: [AIPackageItem], photoPaths: [UUID: String], timeZone: TimeZone = .current) -> String {
        var table = [["file", "kind", "note", "added"]]
        for item in items {
            table.append([photoPaths[item.id] ?? "", item.kind.fileValue, item.note.trimmingCharacters(in: .whitespacesAndNewlines),
                          timestamp(item.added, timeZone: timeZone)])
        }
        return CSV.write(table)
    }

    /// The built-in foods, so the AI uses their exact names: name, name_de, aliases, category,
    /// unit, kcal, protein, carbs, fat (per 100 g or 100 ml) and portions, by name. Catalog foods
    /// the person hid are left out (Nina doesn't find them any more).
    public static func catalogCSV(_ foods: [FoodRecord], hidden: Set<FoodRef> = []) -> String {
        var table = [["name", "name_de", "aliases", "category", "unit", "kcal", "protein", "carbs", "fat", "portions"]]
        let shown = foods.filter { !hidden.contains($0.ref) && $0.unit != .serving }
            .sorted { ($0.name.lowercased(), $0.name) < ($1.name.lowercased(), $1.name) }
        for food in shown {
            let values = food.nutrients
            table.append([
                food.name, food.nameDE, food.aliases.joined(separator: ";"), food.category.rawValue, food.unit.symbol,
                NumberText.plain(values[.energy] ?? 0, decimals: 0), NumberText.plain(values[.protein] ?? 0, decimals: 1),
                NumberText.plain(values[.carbs] ?? 0, decimals: 1), NumberText.plain(values[.fat] ?? 0, decimals: 1),
                food.servings.map { "\($0.en)=\(NumberText.plain($0.amount, decimals: 1))" }.joined(separator: ";"),
            ])
        }
        return CSV.write(table)
    }

    /// "Nina AI Package 2030-01-07.zip"
    public static func fileName(appName: String, day: DayKey) -> String {
        "\(appName) AI Package \(day.rawValue).zip"
    }

    /// What to write to the chat with the zip.
    public static func message(appName: String) -> String {
        "Here is my \(appName) AI package. Open README-for-AI.md in the zip and do exactly what it says. Answer with one CSV file."
    }

    // MARK: Words

    /// "12 photos", "1 photo and 2 notes", "2 notes".
    public static func countText(photos: Int, notes: Int) -> String {
        let photoText = photos == 1 ? "1 photo" : "\(photos) photos"
        let noteText = notes == 1 ? "1 note" : "\(notes) notes"
        if notes == 0 { return photoText }
        if photos == 0 { return noteText }
        return "\(photoText) and \(noteText)"
    }

    /// "850 KB", "2.4 MB".
    public static func sizeText(bytes: Int) -> String {
        if bytes < 1_000_000 { return "\(max(1, (bytes + 500) / 1000)) KB" }
        let tenths = (bytes + 50_000) / 100_000
        return "\(tenths / 10).\(tenths % 10) MB"
    }

    /// About how big the zip gets: the photos plus the texts (the built-in foods are about 125 KB).
    public static func estimatedBytes(photoBytes: Int) -> Int {
        photoBytes + 150_000
    }

    /// Under the download button: "12 photos · 2.4 MB"; with notes only "2 notes".
    public static func downloadDetail(photos: Int, notes: Int, photoBytes: Int) -> String {
        if photos == 0 { return countText(photos: 0, notes: notes) }
        return "\(countText(photos: photos, notes: 0)) · \(sizeText(bytes: estimatedBytes(photoBytes: photoBytes)))"
    }

    /// "Download AI Package · 12 photos · 2.4 MB"; with notes only "Download AI Package · 2 notes".
    public static func downloadTitle(photos: Int, notes: Int, photoBytes: Int) -> String {
        if photos == 0, notes == 0 { return "Download AI Package" }
        return "Download AI Package · " + downloadDetail(photos: photos, notes: notes, photoBytes: photoBytes)
    }

    /// After an import from the AI package: "Remove the 12 photos you sent?"
    public static func removeQuestion(photos: Int, notes: Int) -> String {
        "Remove the \(countText(photos: photos, notes: notes)) you sent?"
    }

    /// "Removed 12 photos", "Removed 1 note".
    public static func removedText(photos: Int, notes: Int) -> String {
        "Removed \(countText(photos: photos, notes: notes))"
    }

    // MARK: Helpers

    /// "2030-01-07 08:15" in the device's time zone.
    static func timestamp(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        func two(_ value: Int?) -> String {
            let number = value ?? 0
            return number < 10 ? "0\(number)" : "\(number)"
        }
        return "\(parts.year ?? 2000)-\(two(parts.month))-\(two(parts.day)) \(two(parts.hour)):\(two(parts.minute))"
    }

    /// Rows of a CSV without its header.
    static func rowCount(_ csv: String) -> Int {
        max(0, CSV.parse(csv).count - 1)
    }

    /// Meals and recipes in a meals & recipes file (its rows are ingredients).
    static func recipeCount(_ csv: String) -> Int {
        let rows = CSV.parse(csv)
        guard let header = rows.first, let column = header.firstIndex(of: "recipe") else { return 0 }
        return Set(rows.dropFirst().compactMap { column < $0.count ? $0[column] : nil }.filter { !$0.isEmpty }).count
    }
}
