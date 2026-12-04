import Foundation
import CoreGraphics
import ImageIO
import Observation
import BinisoftKit
import NinaCore

// The AI package's photos and notes on this device: Application Support/AI Package holds the
// JPEGs, their thumbnails and items.json. Nothing of it is in SwiftData, so it is never synced
// and never in Nina's backups; the folder is also left out of the device's own backup. A photo
// is turned upright, downscaled to 1600 px on the long side and saved as JPEG (0.8) with the same
// ImageIO code as the progress photos – the new file has no location or camera details. Removing
// takes items off the list at once; their files stay until the next launch, so Undo can bring
// them back.

@MainActor
@Observable
final class AIPackageStore {
    /// The person's package on this device.
    static let device = AIPackageStore(demo: false)
    /// Made-up items for the demo and the tour's practice page (a temporary folder).
    static let demo = AIPackageStore(demo: true)

    /// The demo's store in the demo and on the tour's practice page, else this device's.
    static func current(_ app: AppModel) -> AIPackageStore {
        app.launch.isDemo || app.isSandbox ? demo : device
    }

    private(set) var items: [AIPackageItem] = []
    /// Photos being read and downscaled right now.
    private(set) var working = 0
    let isDemo: Bool
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(demo: Bool) {
        isDemo = demo
    }

    // MARK: The folder

    /// Application Support/AI Package (the demo: a temporary folder).
    var folder: URL? {
        let manager = FileManager.default
        if isDemo { return manager.temporaryDirectory.appendingPathComponent("AI Package Demo", isDirectory: true) }
        return manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(AIPackage.folderName, isDirectory: true)
    }

    func photoURL(_ id: UUID) -> URL? {
        folder?.appendingPathComponent(AIPackage.photoFile(id))
    }

    func thumbnailURL(_ id: UUID) -> URL? {
        folder?.appendingPathComponent(AIPackage.thumbnailFile(id))
    }

    /// The folder, made on first use and left out of the device backup.
    private func madeFolder() -> URL? {
        guard var url = folder else { return nil }
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            do {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            } catch {
                AppLog.error("AI package folder: \(error.localizedDescription)", category: "import")
                return nil
            }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return url
    }

    // MARK: Loading and saving

    /// Reads the list once per launch and removes the files of items removed last time (and what
    /// an earlier launch's zips and drops left in tmp). The demo starts again with its made-up
    /// items on every launch.
    func prepare() {
        guard !isLoaded else { return }
        isLoaded = true
        // Zips and copies of dropped images an earlier launch left in tmp.
        AIPackageExport.clearEarlierZips()
        try? FileManager.default.removeItem(at: AIPackageDropped.dropsFolder)
        if isDemo {
            if let folder { try? FileManager.default.removeItem(at: folder) }
            guard let folder = madeFolder() else { return }
            items = AIPackageDemo.seed(into: folder)
            flush()
            return
        }
        guard let folder else { return }
        let data = try? Data(contentsOf: folder.appendingPathComponent(AIPackage.listFile))
        // A photo whose file is gone is left out.
        items = AIPackageList.decode(data).items.filter { item in
            guard item.hasPhoto, let url = photoURL(item.id) else { return true }
            return FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in AIPackage.leftovers(files: files, items: items) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// Writes the list now.
    func flush() {
        saveTask?.cancel()
        saveTask = nil
        guard isLoaded, let folder = madeFolder() else { return }
        do {
            try AIPackageList(items: items).encoded().write(to: folder.appendingPathComponent(AIPackage.listFile), options: .atomic)
        } catch {
            AppLog.error("AI package list: \(error.localizedDescription)", category: "import")
        }
    }

    /// Writes the list a moment after the last keystroke.
    private func saveSoon() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    // MARK: Changing

    /// Downscales a photo (off the main thread), saves it without location or camera details and
    /// adds it as a package label. False when it isn't an image or can't be saved.
    @discardableResult
    func addPhoto(_ data: Data, kind: AIPackageKind = AIPackageKind.photoDefault) async -> Bool {
        guard let folder = madeFolder() else { return false }
        working += 1
        let id = UUID()
        let photo = folder.appendingPathComponent(AIPackage.photoFile(id))
        let thumbnail = folder.appendingPathComponent(AIPackage.thumbnailFile(id))
        let bytes = await Task.detached(priority: .userInitiated) { () -> Int? in
            guard let processed = AIPackagePhotos.process(data) else { return nil }
            do {
                try processed.image.write(to: photo, options: .atomic)
                try processed.thumbnail.write(to: thumbnail, options: .atomic)
            } catch {
                return nil
            }
            return processed.image.count
        }.value
        working -= 1
        guard let bytes else { return false }
        items.append(AIPackageItem(id: id, kind: kind, added: Date(), hasPhoto: true, bytes: bytes))
        flush()
        return true
    }

    /// A note on its own (a usual meal by default).
    @discardableResult
    func addNote() -> UUID {
        let item = AIPackageItem(kind: AIPackageKind.noteDefault, added: Date(), hasPhoto: false)
        items.append(item)
        flush()
        return item.id
    }

    func setKind(_ kind: AIPackageKind, for id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].kind != kind else { return }
        items[index].kind = kind
        flush()
    }

    func setNote(_ note: String, for id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].note != note else { return }
        items[index].note = note
        saveSoon()
    }

    /// Takes the items off the list (their files stay until the next launch, for Undo).
    func remove(_ ids: Set<UUID>) -> AIPackageRemoval {
        let removal = AIPackage.remove(ids, from: &items)
        flush()
        return removal
    }

    /// Undo of `remove`.
    func restore(_ removal: AIPackageRemoval) {
        AIPackage.restore(removal, into: &items)
        flush()
    }

    /// These items went into a package.
    func markSent(_ ids: [UUID], at date: Date) {
        let sent = Set(ids)
        for index in items.indices where sent.contains(items[index].id) { items[index].sent = date }
        flush()
    }

    // MARK: Counts

    var photoCount: Int { items.filter(\.hasPhoto).count }
    var noteCount: Int { items.count - photoCount }
    var photoBytes: Int { items.reduce(0) { $0 + $1.bytes } }
    /// The items that went into a package.
    var sentItems: [AIPackageItem] { items.filter { $0.sent != nil } }
}

/// The photo pipeline of the progress photos (`BodyPhotoImages`) at the AI package's sizes.
enum AIPackagePhotos {
    struct Processed: Sendable {
        let image: Data
        let thumbnail: Data
    }

    /// Upright, at most 1600 px on the long side, JPEG 0.8 without metadata, plus a 240 px
    /// thumbnail; nil when the data isn't an image.
    static func process(_ data: Data) -> Processed? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return process(source)
    }

    static func process(_ source: CGImageSource) -> Processed? {
        guard let full = BodyPhotoImages.downscaled(source, maxPixels: AIPackage.photoPixels),
              let image = BodyPhotoImages.jpeg(full, quality: AIPackage.photoQuality),
              let small = CGImageSourceCreateWithData(image as CFData, nil),
              let thumb = BodyPhotoImages.downscaled(small, maxPixels: AIPackage.thumbnailPixels),
              let thumbnail = BodyPhotoImages.jpeg(thumb, quality: AIPackage.thumbnailQuality) else { return nil }
        return Processed(image: image, thumbnail: thumbnail)
    }
}
