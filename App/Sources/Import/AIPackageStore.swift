import Foundation
import CoreGraphics
import ImageIO
import Observation
import BinisoftKit
import NinaCore

// The AI package's photos and notes on this device: Application Support/AI Package holds the
// JPEGs, their thumbnails and items.json (with the request – what the AI should do – since round 8). Nothing of it is in SwiftData, so it is never synced
// and never in Nina's backups; the folder is also left out of the device's own backup. A photo
// keeps its full size and quality (`AIPackage.keeping`): an upright JPEG keeps its own bytes with
// its location and camera details taken out; HEIC, PNG and turned photos are saved upright as a
// full-size JPEG at 95 % without them. Removing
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
    /// What the AI should do (round 8): the words, the days, and how it last went into a package.
    private(set) var request = AIPackageRequest()
    /// Photos being read and saved right now.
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
                AppLog.error("AI package folder: \(LogText.error(error))", category: "import")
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
            request = AIPackageDemo.request
            flush()
            return
        }
        guard let folder else { return }
        let data = try? Data(contentsOf: folder.appendingPathComponent(AIPackage.listFile))
        let list = AIPackageList.decode(data)
        request = list.request ?? AIPackageRequest()
        // A photo whose file is gone is left out.
        items = list.items.filter { item in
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
            // An empty request isn't kept.
            let asked = request == AIPackageRequest() ? nil : request
            try AIPackageList(items: items, request: asked).encoded().write(to: folder.appendingPathComponent(AIPackage.listFile),
                                                                             options: .atomic)
        } catch {
            AppLog.error("AI package list: \(LogText.error(error))", category: "import")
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

    /// Saves a photo at full quality (off the main thread) without location or camera details and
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

    // MARK: The request

    /// The words as they are typed (saved a moment after the last keystroke).
    func setRequestText(_ text: String) {
        guard request.text != text else { return }
        request.text = text
        saveSoon()
    }

    /// A quick pick: its days, and its words unless the field has words of one's own.
    func choose(_ pick: AIPackageRequest.Pick) {
        request.choose(pick)
        flush()
    }

    /// Days set by hand (1 to 14, from 30 days back to 30 ahead).
    func setRange(start: DayKey, days: Int, today: DayKey) {
        request.setRange(start: start, days: days, today: today)
        flush()
    }

    /// The request is empty again.
    func clearRequest() {
        request.clear()
        flush()
    }

    /// Undo of `clearRequest`.
    func restoreRequest(_ request: AIPackageRequest) {
        self.request = request
        flush()
    }

    /// The request went into a package as it reads today.
    func markRequestSent(today: DayKey) {
        guard request.isActive else { return }
        request.sentAs = request.fingerprint(today: today)
        flush()
    }

    // MARK: Counts

    var photoCount: Int { items.filter(\.hasPhoto).count }
    var noteCount: Int { items.count - photoCount }
    var photoBytes: Int { items.reduce(0) { $0 + $1.bytes } }
    /// The items that went into a package.
    var sentItems: [AIPackageItem] { items.filter { $0.sent != nil } }
}

/// The AI package's photos: full size and quality, without location or camera details, plus a
/// 240 px thumbnail for the list (the progress photos' ImageIO helpers, `BodyPhotoImages`).
enum AIPackagePhotos {
    struct Processed: Sendable {
        let image: Data
        let thumbnail: Data
    }

    /// The photo as `AIPackage.keeping` says and its thumbnail; nil when the data isn't an image.
    static func process(_ data: Data) -> Processed? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return process(source)
    }

    static func process(_ source: CGImageSource) -> Processed? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let type = CGImageSourceGetType(source) as String?
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue
        let image: Data?
        switch AIPackage.keeping(typeIdentifier: type, orientation: orientation) {
        case .ownBytes:
            image = ownBytes(source) ?? fullSizeJPEG(source, properties)
        case .fullSizeJPEG:
            image = fullSizeJPEG(source, properties)
        }
        guard let image,
              let thumb = BodyPhotoImages.downscaled(source, maxPixels: AIPackage.thumbnailPixels),
              let thumbnail = BodyPhotoImages.jpeg(thumb, quality: AIPackage.thumbnailQuality) else { return nil }
        return Processed(image: image, thumbnail: thumbnail)
    }

    /// The JPEG's own compressed picture with its metadata replaced by none (no location, no camera
    /// details): ImageIO copies it without re-encoding. Nil when that isn't possible, or when the
    /// copy still has a location or another size – then the full-size JPEG is made instead.
    private static func ownBytes(_ source: CGImageSource) -> Data? {
        guard let type = CGImageSourceGetType(source) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, type, 1, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageDestinationMetadata: CGImageMetadataCreateMutable(),
            kCGImageDestinationMergeMetadata: false,
            kCGImageMetadataShouldExcludeGPS: true,
            kCGImageMetadataShouldExcludeXMP: true,
        ]
        // No Finalize: the copy writes the destination itself.
        guard CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, nil) else { return nil }
        let copy = data as Data
        guard let check = CGImageSourceCreateWithData(copy as CFData, nil),
              let before = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let after = CGImageSourceCopyPropertiesAtIndex(check, 0, nil) as? [CFString: Any],
              after[kCGImagePropertyGPSDictionary] == nil,
              (after[kCGImagePropertyPixelWidth] as? NSNumber) == (before[kCGImagePropertyPixelWidth] as? NSNumber),
              (after[kCGImagePropertyPixelHeight] as? NSNumber) == (before[kCGImagePropertyPixelHeight] as? NSNumber)
        else { return nil }
        return copy
    }

    /// The whole picture upright, as a JPEG at `AIPackage.photoQuality` without metadata.
    private static func fullSizeJPEG(_ source: CGImageSource, _ properties: [CFString: Any]?) -> Data? {
        let width = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let longest = max(width, height)
        guard longest > 0, let upright = BodyPhotoImages.downscaled(source, maxPixels: longest) else { return nil }
        return BodyPhotoImages.jpeg(upright, quality: AIPackage.photoQuality)
    }
}
