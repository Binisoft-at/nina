import SwiftUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

// Making the AI package: what Nina already has comes from the exports of Import & Export (own
// foods, meals & recipes, goals & settings – the same files, so ids and names are the ones an
// import matches), the built-in foods from the bundled catalog, the request's days (round 8:
// goals, entries and water of each day), then everything is streamed into
// "Nina AI Package 2030-01-07.zip" in a new temporary folder, off the main thread. The share
// sheet gets the zip only when the person picks where it goes; the Mac's save panel gets a copy.
// The zips live in tmp/AI Package Zips: one is removed once it is ten minutes old (or right after
// the Mac's save panel has its bytes); what an earlier launch left there goes when the screen
// first opens.

@MainActor
enum AIPackageExport {
    enum Failure: LocalizedError {
        case empty

        var errorDescription: String? { "There is nothing in the package yet – ask for something or add a photo or a note." }
    }

    /// The folders of the zips made since launch, removed once they are ten minutes old (the share
    /// sheet may still be reading a newer one).
    private static var madeFolders: [(url: URL, made: Date)] = []
    /// The zips of an earlier launch are gone (`clearEarlierZips`).
    private static var clearedEarlier = false

    /// Where the zips are made (each in a folder of its own, so it keeps its file name).
    static var zipsFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("AI Package Zips", isDirectory: true)
    }

    /// Writes the zip and, with `marksSent`, marks its items and its request as sent; returns its URL.
    /// With a request the zip also has its days (`AIPackageDays`).
    static func write(app: AppModel, store: AIPackageStore, marksSent: Bool = true) async throws -> URL {
        store.flush()
        let items = store.items
        let today = app.today
        let planning = store.request.isActive ? AIPackageDays.planning(store.request, app: app) : nil
        guard !items.isEmpty || planning != nil else { throw Failure.empty }
        var photos: [UUID: URL] = [:]
        for item in items where item.hasPhoto {
            if let url = store.photoURL(item.id) { photos[item.id] = url }
        }
        let myFoods = ImportExports.text(.foods, app: app)
        let meals = ImportExports.text(.recipes, app: app)
        let settings = ImportExports.settingsText(app)
        // Catalog foods the person hid aren't found by an import any more.
        let hidden = Set(app.store.foods().filter { $0.isHidden && !$0.catalogID.isEmpty }.map { FoodRef($0.catalogID) })
        let name = AIPackage.fileName(appName: AppInfo.name, day: app.today)
        let appName = AppInfo.name
        let created = Date()
        clearEarlierZips()
        for old in madeFolders where created.timeIntervalSince(old.made) > 600 {
            try? FileManager.default.removeItem(at: old.url)
        }
        madeFolders.removeAll { created.timeIntervalSince($0.made) > 600 }
        let folder = zipsFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        madeFolders.append((url: folder, made: created))
        let url = try await Task.detached(priority: .userInitiated) { () throws -> URL in
            let inventory = AIPackage.Inventory(myFoods: myFoods, mealsAndRecipes: meals,
                                                builtInFoods: AIPackage.catalogCSV(FoodCatalog.bundled.foods, hidden: hidden),
                                                settings: settings)
            let entries = AIPackage.entries(items: items, inventory: inventory, appName: appName, created: created, planning: planning)
            return try AIPackageZipFile.write(entries, photos: photos, to: folder.appendingPathComponent(name), created: created)
        }.value
        if marksSent {
            store.markSent(items.map(\.id), at: created)
            if planning != nil { store.markRequestSent(today: today) }
        }
        // Counts only: the request's words stay out of the log (the log is copied for support).
        AppLog.info("AI package made: \(items.count) items, \(planning?.days.count ?? 0) days", category: "import")
        return url
    }

    /// Removes what an earlier launch left in tmp/AI Package Zips (once a launch, before its first zip).
    static func clearEarlierZips() {
        guard !clearedEarlier else { return }
        clearedEarlier = true
        try? FileManager.default.removeItem(at: zipsFolder)
    }

    /// Removes a zip made by `write` (and its folder) once nothing reads it any more.
    static func discard(_ url: URL) {
        let folder = url.deletingLastPathComponent()
        guard madeFolders.contains(where: { $0.url.standardizedFileURL == folder.standardizedFileURL }) else { return }
        try? FileManager.default.removeItem(at: folder)
        madeFolders.removeAll { $0.url.standardizedFileURL == folder.standardizedFileURL }
    }
}

/// The days of the request as the package shows them: each day's plan targets and day type, its
/// live entries (any status) and its water. Only what Nina keeps – nothing read from Apple Health
/// (no active energy, no Health weigh-ins); the goals are the plan's.
@MainActor
enum AIPackageDays {
    static func planning(_ request: AIPackageRequest, app: AppModel) -> AIPackage.Planning {
        let today = app.today
        let range = request.range(today: today)
        let settings = app.settings
        var entries: [String: [DiaryDraft]] = [:]
        for entry in app.store.entries(from: range.start, through: range.end) {
            entries[entry.day, default: []].append(entry.draft)
        }
        var water: [String: Double] = [:]
        for log in app.store.water(from: range.start, through: range.end) {
            water[log.day, default: 0] += log.amount
        }
        let days = range.all.map { day in
            AIPackageDay(day: day, dayType: settings.dayType(for: day)?.name ?? "", targets: settings.targets(for: day),
                         entries: entries[day.rawValue] ?? [], water: water[day.rawValue] ?? 0)
        }
        return AIPackage.Planning(text: request.trimmedText, days: days, meals: settings.meals, today: today)
    }
}

/// Streams the package's files into a zip (`ZipWriter`), reading each photo when its turn comes.
enum AIPackageZipFile {
    static func write(_ entries: [AIPackage.Entry], photos: [UUID: URL], to url: URL, created: Date) throws -> URL {
        let manager = FileManager.default
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard manager.createFile(atPath: url.path(percentEncoded: false), contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        let writer = ZipWriter(modified: created) { (data: Data) throws in
            try handle.write(contentsOf: data)
        }
        for entry in entries {
            switch entry.content {
            case .text(let text):
                try writer.add(entry.path, data: Data(text.utf8))
            case .photo(let id):
                guard let file = photos[id] else { throw CocoaError(.fileNoSuchFile) }
                try writer.add(entry.path, data: try Data(contentsOf: file))
            }
        }
        try writer.finish()
        return url
    }
}

/// The package for the share sheet (with the message for the chat), made only when the person
/// picks where it goes.
struct AIPackageShareFile: Transferable {
    let app: AppModel
    let store: AIPackageStore

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .zip) { (file: AIPackageShareFile) in
            let url = try await AIPackageExport.write(app: file.app, store: file.store)
            return SentTransferredFile(url)
        }
    }
}

/// The zip for the Mac's save panel.
struct AIPackageZipDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// What can be dropped on the AI package: images (a new photo each) or the AI's answer. An image
/// file is copied to tmp/AI Package Drops while the system still holds it, so a big drop is read
/// and downscaled one photo at a time (`AIPackageView` removes each copy once it is added).
enum AIPackageDropped: Transferable {
    case image(Data)
    case imageFile(URL)
    case answer(ImportDroppedText)

    static var dropsFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("AI Package Drops", isDirectory: true)
    }

    /// A copy of a dropped file that outlives the drop.
    static func copy(_ file: URL) throws -> URL {
        let folder = dropsFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = file.pathExtension.isEmpty ? UUID().uuidString : UUID().uuidString + "." + file.pathExtension
        let copy = folder.appendingPathComponent(name)
        try FileManager.default.copyItem(at: file, to: copy)
        return copy
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .commaSeparatedText) { (received: ReceivedTransferredFile) in
            AIPackageDropped.answer(try ImportDroppedText(file: received.file))
        }
        FileRepresentation(importedContentType: .tabSeparatedText) { (received: ReceivedTransferredFile) in
            AIPackageDropped.answer(try ImportDroppedText(file: received.file))
        }
        // Files (Finder, Files, Photos on the Mac) – read while the system still holds the file.
        FileRepresentation(importedContentType: .image) { (received: ReceivedTransferredFile) in
            AIPackageDropped.imageFile(try AIPackageDropped.copy(received.file))
        }
        // Image data without a file (an image dragged out of another app).
        DataRepresentation(importedContentType: .image) { (data: Data) in
            AIPackageDropped.image(data)
        }
        DataRepresentation(importedContentType: .plainText) { (data: Data) in
            AIPackageDropped.answer(ImportDroppedText(name: "", text: CSV.decode(data)))
        }
    }
}
