import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import Observation
import BinisoftKit
import NinaCore

// Round 12: the testing notes on this device (NinaCore `TestingNotebook`) – Application Support/
// Nina/Device only/Testing Notes holds notes.json and files/ (screenshots, pictures, videos and
// their previews). Never synced and never in a backup: the folder is left out of the device's own
// backup, like Ask Nina's chats. The demo keeps made-up notes in a temporary folder.
//
// Pictures keep their full size without location or camera details (`AIPackagePhotos.process`);
// videos are copied without location and other personal details (`AVMetadataItemFilter.forSharing`).
// Removing takes notes off the list at once; their files go at the next launch, so Undo can bring
// them back. Notes sent more than 30 days ago go then too.

@MainActor
@Observable
final class TestingNotesStore {
    static let device = TestingNotesStore(demo: false)
    static let demo = TestingNotesStore(demo: true)

    /// The demo's notes in the demo, else this device's (the tour's practice page included: a note
    /// written there is about the real app).
    static func current(_ app: AppModel) -> TestingNotesStore {
        app.launch.isDemo ? demo : device
    }

    static let folderName = "Testing Notes"
    static let listFile = "notes.json"
    static let filesFolderName = "files"

    private(set) var notebook = TestingNotebook()
    /// Files are being read and saved right now.
    private(set) var working = 0
    /// The files of a note being edited (not saved yet): kept from the sweep.
    var editingFiles: Set<String> = []
    let isDemo: Bool
    @ObservationIgnored private var isLoaded = false

    init(demo: Bool) {
        isDemo = demo
    }

    var waiting: [TestingNote] { notebook.waiting }

    // MARK: Folders

    /// Device only/Testing Notes (the demo: a temporary folder).
    var folder: URL? {
        if isDemo {
            return FileManager.default.temporaryDirectory.appendingPathComponent("Testing Notes Demo", isDirectory: true)
        }
        return DeviceOnlyFile<TestingNotebook>.folder?.appendingPathComponent(Self.folderName, isDirectory: true)
    }

    var filesFolder: URL? {
        folder?.appendingPathComponent(Self.filesFolderName, isDirectory: true)
    }

    func fileURL(_ attachment: TestingAttachment) -> URL? {
        filesFolder?.appendingPathComponent(attachment.fileName)
    }

    func thumbnailURL(_ attachment: TestingAttachment) -> URL? {
        guard let url = filesFolder?.appendingPathComponent(attachment.thumbnailName),
              FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        return url
    }

    /// The files folder, made on first use; the whole Testing Notes folder stays out of backups.
    private func madeFilesFolder() -> URL? {
        guard let folder, let files = filesFolder else { return nil }
        do {
            try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            DeviceOnlyFile<TestingNotebook>.excludeFromBackup(folder)
            return files
        } catch {
            AppLog.error("Testing notes folder: \(LogText.error(error))", category: "testing")
            return nil
        }
    }

    // MARK: Loading and saving

    /// Reads the notes once per launch, removes notes sent long ago and files no note uses.
    func prepare() {
        guard !isLoaded else { return }
        isLoaded = true
        if isDemo {
            if let folder { try? FileManager.default.removeItem(at: folder) }
            guard let files = madeFilesFolder() else { return }
            notebook = TestingNotesDemo.seed(into: files)
            return
        }
        guard let folder else { return }
        notebook = TestingNotebook.decode(try? Data(contentsOf: folder.appendingPathComponent(Self.listFile)))
        let swept = notebook.sweepSent(now: Date())
        if !swept.isEmpty { flush() }
        sweepFiles()
    }

    /// Removes the files no note uses (and none being edited).
    private func sweepFiles() {
        guard let files = filesFolder else { return }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: files.path(percentEncoded: false))) ?? []
        for name in TestingNotebook.leftovers(files: names, notebook: notebook, keeping: editingFiles) {
            try? FileManager.default.removeItem(at: files.appendingPathComponent(name))
        }
    }

    private func flush() {
        guard !isDemo, let folder else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            DeviceOnlyFile<TestingNotebook>.excludeFromBackup(folder)
            let url = folder.appendingPathComponent(Self.listFile)
            try notebook.encoded().write(to: url, options: .atomic)
            DeviceOnlyFile<TestingNotebook>.excludeFromBackup(url)
        } catch {
            AppLog.error("Testing notes not saved: \(LogText.error(error))", category: "testing")
        }
    }

    // MARK: Changing

    /// Saves the note (an empty one is removed); true when it is kept.
    @discardableResult
    func save(_ note: TestingNote) -> Bool {
        prepare()
        let kept = notebook.save(note, now: Date())
        flush()
        // Counts only: the words stay out of the log (the log is copied for support).
        AppLog.info("Testing note saved: \(note.attachments.count) files, \(notebook.waiting.count) waiting", category: "testing")
        return kept
    }

    /// Takes notes off the list (their files stay until the next launch, for Undo).
    func remove(_ ids: Set<UUID>) -> [TestingNote] {
        let removed = notebook.remove(ids)
        flush()
        return removed
    }

    func restore(_ removed: [TestingNote]) {
        notebook.restore(removed)
        flush()
    }

    func markSent(_ ids: [UUID], at date: Date) {
        notebook.markSent(ids, at: date)
        flush()
    }

    func markWaiting(_ ids: Set<UUID>) {
        notebook.markWaiting(ids)
        flush()
    }

    /// Removes the notes already sent, with their files at the next launch.
    func removeSent() -> [TestingNote] {
        remove(Set(notebook.sentNotes.map(\.id)))
    }

    /// The files of attachments that never made it into a saved note (a cancelled editor).
    func discard(_ attachments: [TestingAttachment]) {
        let used = notebook.fileNames
        for attachment in attachments where !used.contains(attachment.fileName) {
            if let url = fileURL(attachment) { try? FileManager.default.removeItem(at: url) }
            if let url = filesFolder?.appendingPathComponent(attachment.thumbnailName) { try? FileManager.default.removeItem(at: url) }
            editingFiles.remove(attachment.fileName)
            editingFiles.remove(attachment.thumbnailName)
        }
    }

    // MARK: Adding files

    /// Nina's own screen (PNG) as it was.
    func addScreen(_ png: Data) async -> TestingAttachment? {
        await addImage(png, kind: .screen, fileExtension: "png", keepBytes: true)
    }

    /// A picture from Photos or Files: full size, without location or camera details.
    func addPicture(_ data: Data) async -> TestingAttachment? {
        await addImage(data, kind: .image, fileExtension: "jpg", keepBytes: false)
    }

    private func addImage(_ data: Data, kind: TestingAttachment.Kind, fileExtension: String, keepBytes: Bool) async -> TestingAttachment? {
        guard let files = madeFilesFolder() else { return nil }
        working += 1
        defer { working -= 1 }
        let processed = await Task.detached(priority: .userInitiated) { () -> (image: Data, thumbnail: Data, ext: String)? in
            if keepBytes {
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let thumb = BodyPhotoImages.downscaled(source, maxPixels: TestingNotesStore.thumbnailPixels),
                      let thumbnail = BodyPhotoImages.jpeg(thumb, quality: 0.8) else { return nil }
                return (data, thumbnail, fileExtension)
            }
            guard let processed = AIPackagePhotos.process(data) else { return nil }
            // A JPEG keeps its own bytes; anything else became a JPEG.
            return (processed.image, processed.thumbnail, "jpg")
        }.value
        guard let processed else {
            AppLog.notice("Testing note: a file wasn't a picture", category: "testing")
            return nil
        }
        let attachment = TestingAttachment(kind: kind, fileExtension: processed.ext, bytes: processed.image.count)
        do {
            try processed.image.write(to: files.appendingPathComponent(attachment.fileName), options: .atomic)
            try processed.thumbnail.write(to: files.appendingPathComponent(attachment.thumbnailName), options: .atomic)
        } catch {
            AppLog.error("Testing note: picture not saved: \(LogText.error(error))", category: "testing")
            return nil
        }
        editingFiles.formUnion([attachment.fileName, attachment.thumbnailName])
        return attachment
    }

    enum VideoProblem: Error {
        case tooLarge
        case unreadable
    }

    /// A video (a screen recording): copied without location and other personal details, with its
    /// first frame as the preview. The file at `url` is the caller's (a temporary copy).
    func addVideo(from url: URL) async -> Result<TestingAttachment, VideoProblem> {
        guard let files = madeFilesFolder() else { return .failure(.unreadable) }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= TestingNotebook.maxVideoBytes else { return .failure(.tooLarge) }
        working += 1
        defer { working -= 1 }
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            return .failure(.unreadable)
        }
        session.metadataItemFilter = AVMetadataItemFilter.forSharing()
        let attachment = TestingAttachment(kind: .video, fileExtension: "mov", bytes: 0)
        let target = files.appendingPathComponent(attachment.fileName)
        do {
            try await session.export(to: target, as: .mov)
        } catch {
            AppLog.error("Testing note: video not copied: \(LogText.error(error))", category: "testing")
            try? FileManager.default.removeItem(at: target)
            return .failure(.unreadable)
        }
        let bytes = (try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? size
        let saved = TestingAttachment(id: attachment.id, kind: .video, fileExtension: "mov", bytes: bytes)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: target))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: Self.thumbnailPixels, height: Self.thumbnailPixels)
        if let frame = try? await generator.image(at: .zero).image,
           let thumbnail = BodyPhotoImages.jpeg(frame, quality: 0.8) {
            try? thumbnail.write(to: files.appendingPathComponent(saved.thumbnailName), options: .atomic)
        }
        editingFiles.formUnion([saved.fileName, saved.thumbnailName])
        return .success(saved)
    }

    /// The previews' longest side.
    nonisolated static let thumbnailPixels = 360
}
