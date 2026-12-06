import Testing
import Foundation
import BinisoftKitCore
@testable import NinaCore

/// The AI package's lists, files and words. Made-up data only.
@Suite struct AIPackageTests {
    static let utc = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    /// 2030-01-07 08:15:30 UTC.
    static let created = Date(timeIntervalSince1970: 1_894_004_130)

    static func item(_ kind: AIPackageKind, _ note: String = "", photo: Bool = true, minutes: Double = 0, bytes: Int = 400_000) -> AIPackageItem {
        AIPackageItem(kind: kind, note: note, added: created.addingTimeInterval(minutes * 60), hasPhoto: photo, bytes: photo ? bytes : 0)
    }

    @Test func photosKeepTheirFullQuality() {
        // An upright JPEG keeps its own bytes (only location and camera details go).
        #expect(AIPackage.keeping(typeIdentifier: "public.jpeg", orientation: 1) == .ownBytes)
        #expect(AIPackage.keeping(typeIdentifier: "public.jpeg", orientation: nil) == .ownBytes)
        #expect(AIPackage.keeping(typeIdentifier: "PUBLIC.JPEG", orientation: 1) == .ownBytes)
        // A turned JPEG would arrive sideways; HEIC, PNG and anything else become a full-size JPEG.
        #expect(AIPackage.keeping(typeIdentifier: "public.jpeg", orientation: 6) == .fullSizeJPEG)
        #expect(AIPackage.keeping(typeIdentifier: "public.heic", orientation: 1) == .fullSizeJPEG)
        #expect(AIPackage.keeping(typeIdentifier: "public.png", orientation: nil) == .fullSizeJPEG)
        #expect(AIPackage.keeping(typeIdentifier: nil, orientation: nil) == .fullSizeJPEG)
        // Re-saving never goes below 95 %.
        #expect(AIPackage.photoQuality >= 0.95)
    }

    @Test func kindsReadPlainly() {
        #expect(AIPackageKind.allCases.map(\.title) == ["Food", "Package label", "Recipe", "Usual meal"])
        #expect(AIPackageKind.allCases.map(\.fileValue) == ["food", "package label", "recipe", "usual meal"])
        #expect(AIPackageKind.photoDefault == .label)
        #expect(AIPackageKind.noteDefault == .meal)
    }

    @Test func theListSurvivesDamage() throws {
        let photo = Self.item(.label, "Front of the pack")
        let note = Self.item(.meal, "Every day: 50 g oats", photo: false)
        let list = AIPackageList(items: [photo, note])
        #expect(AIPackageList.decode(list.encoded()) == list)
        // A damaged entry, a duplicate and an unknown kind: the rest stays.
        let json = """
        {"version": 1, "items": [
          {"id": "\(photo.id.uuidString)", "kind": "label", "note": "Front", "added": 0, "hasPhoto": true, "bytes": 1200},
          {"id": "not a uuid"},
          {"id": "\(photo.id.uuidString)", "kind": "food", "hasPhoto": true},
          {"id": "\(note.id.uuidString)", "kind": "something new"}
        ]}
        """
        let read = AIPackageList.decode(Data(json.utf8))
        #expect(read.items.map(\.id) == [photo.id, note.id])
        #expect(read.items.first?.bytes == 1200)
        #expect(read.items.last?.kind == .meal, "an unknown kind of a note becomes Usual meal")
        #expect(read.items.last?.hasPhoto == false)
        #expect(AIPackageList.decode(nil).items.isEmpty)
        #expect(AIPackageList.decode(Data("nonsense".utf8)).items.isEmpty)
    }

    @Test func removedPhotosAreSweptOnlyWhenNothingUsesThem() {
        let kept = Self.item(.food)
        let note = Self.item(.meal, photo: false)
        let gone = UUID()
        let files = [AIPackage.listFile, AIPackage.photoFile(kept.id), AIPackage.thumbnailFile(kept.id),
                     AIPackage.photoFile(gone), AIPackage.thumbnailFile(gone), ".DS_Store"]
        #expect(AIPackage.leftovers(files: files, items: [kept, note]) == [AIPackage.photoFile(gone), AIPackage.thumbnailFile(gone)].sorted())
    }

    @Test func removeAndUndoKeepTheOrder() {
        let items = (0..<5).map { Self.item(.label, "\($0)", minutes: Double($0)) }
        var list = items
        let removal = AIPackage.remove([items[1].id, items[3].id], from: &list)
        #expect(list.map(\.note) == ["0", "2", "4"])
        #expect(removal.positions == [1, 3])
        #expect(removal.photos == 2)
        AIPackage.restore(removal, into: &list)
        #expect(list == items)
        // Undo twice changes nothing more.
        AIPackage.restore(removal, into: &list)
        #expect(list == items)
    }

    @Test func photosAreNumberedInTheListsOrder() {
        var items = (0..<11).map { Self.item(.label, minutes: Double($0)) }
        items.insert(Self.item(.meal, "note", photo: false), at: 2)
        let paths = AIPackage.photoPaths(items)
        #expect(paths.count == 11)
        #expect(paths[items[0].id] == "photos/01.jpg")
        #expect(paths[items[2].id] == nil)
        #expect(paths[items[3].id] == "photos/03.jpg")
        #expect(paths[items[11].id] == "photos/11.jpg")
    }

    @Test func itemsCSVHasARowPerItem() {
        let items = [Self.item(.label, "Skyr, plain – \"high protein\"", minutes: 1),
                     Self.item(.meal, "Every weekday:\n50 g oats, 1 banana", photo: false, minutes: 75)]
        let text = AIPackage.itemsCSV(items, photoPaths: AIPackage.photoPaths(items), timeZone: Self.utc)
        let rows = CSV.parse(text)
        #expect(rows.first == ["file", "kind", "note", "added"])
        #expect(rows.count == 3)
        #expect(rows[1] == ["photos/01.jpg", "package label", "Skyr, plain – \"high protein\"", "2030-01-07 08:16"])
        #expect(rows[2] == ["", "usual meal", "Every weekday:\n50 g oats, 1 banana", "2030-01-07 09:30"])
    }

    @Test func builtInFoodsListEveryCatalogFoodOnce() throws {
        let catalog = FoodCatalog.bundled.foods
        #expect(catalog.count > 1000)
        let oats = try #require(catalog.first { $0.name == "Rolled oats" })
        let text = AIPackage.catalogCSV(catalog, hidden: [oats.ref])
        let rows = CSV.parse(text)
        #expect(rows.first == ["name", "name_de", "aliases", "category", "unit", "kcal", "protein", "carbs", "fat", "portions"])
        #expect(rows.count == catalog.count) // header + every food but the hidden one
        #expect(!rows.contains { $0.first == "Rolled oats" })
        let banana = try #require(rows.first { $0.first == "Banana" })
        #expect(banana[1] == "Banane")
        #expect(banana[3] == "fruit")
        #expect(banana[4] == "g")
        #expect(Double(banana[5]) != nil)
        #expect(banana[9].contains("="))
        let names = rows.dropFirst().map { $0[0] }
        #expect(Set(names).count == names.count, "names are unique, so the AI can use them")
        #expect(names == names.sorted { ($0.lowercased(), $0) < ($1.lowercased(), $1) })
        #expect(rows.contains { $0.first == "Oat drink" && $0[4] == "ml" })
    }

    @Test func thePackageLayout() throws {
        let items = [Self.item(.label, "Front"), Self.item(.label, "Back"), Self.item(.meal, "Breakfast", photo: false)]
        let inventory = AIPackage.Inventory(myFoods: FoodCSV.export([]), mealsAndRecipes: RecipeCSV.exportWithAllNutrients([]),
                                            builtInFoods: AIPackage.catalogCSV(FoodCatalog.bundled.foods), settings: "setting,value\ngoal,lose\n")
        let entries = AIPackage.entries(items: items, inventory: inventory, appName: "Nina", created: Self.created, timeZone: Self.utc)
        #expect(entries.map(\.path) == ["README-for-AI.md", "items.csv", "photos/01.jpg", "photos/02.jpg", "inventory/my-foods.csv",
                                        "inventory/meals-and-recipes.csv", "inventory/built-in-foods.csv", "inventory/settings.csv"])
        #expect(entries[2].content == .photo(items[0].id))
        #expect(entries[3].content == .photo(items[1].id))
        guard case .text(let readme) = entries[0].content else { Issue.record("no README"); return }
        #expect(readme.contains("Package made 2030-01-07: 2 photos and 1 note."))
        #expect(readme.contains("the 0 foods I already have"))
        #expect(readme.contains("the \(Self.grouped(FoodCatalog.bundled.foods.count)) basic foods built into Nina"))
        #expect(AIPackage.fileName(appName: "Nina", day: DayKey(date: Self.created, calendar: Self.calendar)) == "Nina AI Package 2030-01-07.zip")
    }

    @Test func theReadmeIsTheWholeTask() {
        let info = AIPackage.ReadmeInfo(appName: "Nina", created: Self.created, timeZone: Self.utc, photos: 5, notes: 2, myFoods: 23,
                                        mealsAndRecipes: 1, builtInFoods: 1079)
        let readme = AIPackage.readme(info)
        // Both header lines exactly, every column of both formats, every kind.
        #expect(readme.contains("    " + FoodCSV.header.joined(separator: ",") + "\n"))
        #expect(readme.contains("    " + RecipeCSV.header.joined(separator: ",") + "\n"))
        for column in FoodCSV.columns + RecipeCSV.columns {
            #expect(readme.contains("| \(column.name) | \(column.meaning) |"), "\(column.name)")
        }
        for kind in AIPackageKind.allCases { #expect(readme.contains("**\(kind.fileValue)**")) }
        for path in [AIPackage.itemsPath, AIPackage.myFoodsPath, AIPackage.mealsPath, AIPackage.builtInPath, AIPackage.settingsPath] {
            #expect(readme.contains("`\(path)`"), "\(path)")
        }
        #expect(readme.contains("the 23 foods I already have"))
        #expect(readme.contains("my 1 saved meal or recipe"))
        #expect(readme.contains("the 1,079 basic foods"))
        // It ends with the exact output format.
        let last = readme.components(separatedBy: "\n## ").last ?? ""
        #expect(last.hasPrefix("Your answer: one file, nina-import.csv"))
        #expect(last.contains("exactly one empty line"))
        #expect(readme.hasSuffix("No units in number cells.\n"))
        // Plain text for any AI: no model or company names, no personal data.
        for word in ["ChatGPT", "Claude", "Gemini", "OpenAI", "Anthropic"] { #expect(!readme.contains(word), "\(word)") }
    }

    @Test func wordsForTheScreen() {
        #expect(AIPackage.countText(photos: 12, notes: 0) == "12 photos")
        #expect(AIPackage.countText(photos: 1, notes: 2) == "1 photo and 2 notes")
        #expect(AIPackage.countText(photos: 0, notes: 1) == "1 note")
        #expect(AIPackage.sizeText(bytes: 850_000) == "850 KB")
        #expect(AIPackage.sizeText(bytes: 2_449_999) == "2.4 MB")
        #expect(AIPackage.sizeText(bytes: 2_450_000) == "2.5 MB")
        #expect(AIPackage.sizeText(bytes: 10) == "1 KB")
        #expect(AIPackage.downloadTitle(photos: 12, notes: 2, photoBytes: 2_200_000) == "Download AI Package · 12 photos · 2.4 MB")
        #expect(AIPackage.downloadTitle(photos: 0, notes: 2, photoBytes: 0) == "Download AI Package · 2 notes")
        #expect(AIPackage.downloadTitle(photos: 0, notes: 0, photoBytes: 0) == "Download AI Package")
        #expect(AIPackage.downloadDetail(photos: 3, notes: 1, photoBytes: 1_000_000) == "3 photos · 1.2 MB")
        #expect(AIPackage.downloadDetail(photos: 0, notes: 1, photoBytes: 0) == "1 note")
        #expect(AIPackage.removeQuestion(photos: 12, notes: 0) == "Remove the 12 photos you sent?")
        #expect(AIPackage.removeQuestion(photos: 3, notes: 1) == "Remove the 3 photos and 1 note you sent?")
        #expect(AIPackage.removedText(photos: 1, notes: 0) == "Removed 1 photo")
        #expect(AIPackage.message(appName: "Nina") == "Here is my Nina AI package. Open README-for-AI.md in the zip and do exactly what it says. Answer with one CSV file.")
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar
    }

    static func grouped(_ value: Int) -> String {
        AIPackage.count(value, "x").replacingOccurrences(of: " xs", with: "")
    }
}
