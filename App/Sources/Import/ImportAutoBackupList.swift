import SwiftUI
import BinisoftKit
import NinaCore
#if os(macOS)
import AppKit
#endif

// Import & Export → Automatic Backup → Backups on This iPhone: every automatic backup this device
// made that it still knows about, newest first, with its date, size and folder. Each one has
// Restore… (ImportView's restore preview and flow on that folder: adds only what is missing, one
// Undo), Show in Files / Show in Finder and Delete… (with a confirmation – it is a folder, gone for
// good). One that is gone shows so and can be taken off the list. The order and the words for
// places are in NinaCore (`BackupSchedule.list`); this file looks into the folders, off the main
// thread, and opens a chosen folder through its security-scoped bookmark only while it is needed.

/// A backup folder's place, opened: `stop()` ends the access a chosen folder needs.
struct ImportOpenedFolder {
    let url: URL
    let started: Bool

    func stop() {
        if started { url.stopAccessingSecurityScopedResource() }
    }
}

/// Keeps a chosen folder open while a backup in it is read for the restore preview and restored
/// (its photos are read when Restore is tapped). One at a time; ends with the Import & Export
/// screen (the section's state) or when another one is opened.
final class ImportFolderAccess {
    private var held: ImportOpenedFolder?

    func hold(_ folder: ImportOpenedFolder) {
        held?.stop()
        held = folder
    }

    deinit {
        held?.stop()
    }
}

/// Looking into the backup folders – off the main thread.
enum ImportAutoBackupScan {
    enum DeleteOutcome: Sendable {
        /// The folder is gone now.
        case deleted
        /// It was gone already.
        case gone
        /// A folder of that name holds another backup now (saved by hand later), or isn't a
        /// backup at all: it stays.
        case notThisBackup
        /// The place couldn't be opened or the folder couldn't be removed.
        case failed
    }

    /// Where the person deletes or finds the folders themselves.
    static var fileApp: String {
        #if os(macOS)
        "the Finder"
        #else
        "Files"
        #endif
    }

    /// Nina's own folder, or the chosen folder (`folder`) when it is that place and can be opened.
    static func open(place: String, folder: BackupAutoState.Folder?) -> ImportOpenedFolder? {
        if place == BackupAutoState.appFolder {
            guard let own = ImportAutoBackupJob.ownFolder() else { return nil }
            return ImportOpenedFolder(url: own, started: false)
        }
        guard let folder, folder.id == place, let opened = ImportAutoBackupJob.open(folder) else { return nil }
        return ImportOpenedFolder(url: opened.url, started: opened.started)
    }

    /// What each place of the backups shows: the names in it and the size of each backup that is
    /// there. A place that can't be opened or listed has no scan.
    static func scan(made: [BackupAutoState.Made], folder: BackupAutoState.Folder?) -> [String: BackupFolderScan] {
        var scans: [String: BackupFolderScan] = [:]
        for place in Set(made.map(\.place)) {
            guard let opened = open(place: place, folder: folder) else { continue }
            defer { opened.stop() }
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: opened.url.path(percentEncoded: false)) else { continue }
            var sizes: [String: Int64] = [:]
            for backup in made where backup.place == place {
                let url = opened.url.appendingPathComponent(backup.name, isDirectory: true)
                if ImportAutoBackupJob.isFolder(url), let bytes = size(of: url) { sizes[backup.name] = bytes }
            }
            scans[place] = BackupFolderScan(names: names, sizes: sizes)
        }
        return scans
    }

    /// The bytes of the files in a folder (a file iCloud Drive hasn't downloaded counts with its
    /// full size).
    static func size(of folder: URL) -> Int64? {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys), options: []) else { return nil }
        var total: Int64 = 0
        for case let url as URL in files {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }

    /// Removes an automatic backup's folder, right inside its place – only when it still holds that
    /// backup (its manifest has the same time of writing, like the weekly clean-up checks; one
    /// that isn't downloaded yet must at least have a manifest). Nothing else is ever removed.
    static func delete(_ backup: BackupAutoState.Made, folder: BackupAutoState.Folder?) -> DeleteOutcome {
        guard BackupSchedule.isFolderName(backup.name), let opened = open(place: backup.place, folder: folder) else { return .failed }
        defer { opened.stop() }
        let url = opened.url.appendingPathComponent(backup.name, isDirectory: true)
        guard ImportAutoBackupJob.isFolder(url) else {
            // Listed but not downloaded (iCloud Drive's ".Name.icloud"): Files can delete it.
            let names = (try? FileManager.default.contentsOfDirectory(atPath: opened.url.path(percentEncoded: false))) ?? []
            return BackupSchedule.isListed(backup.name, in: names) ? .failed : .gone
        }
        let inside = (try? FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))) ?? []
        guard BackupSchedule.mayDelete(backup, manifestData: ImportAutoBackupJob.manifestData(in: url), folderNames: inside) else {
            return .notThisBackup
        }
        return ImportAutoBackupJob.remove(url) ? .deleted : .failed
    }
}

extension ImportAutoBackup {
    /// The backup's folder for the restore preview; a chosen folder stays open in `access` until
    /// the restore is done (or the screen closes). nil when its place can't be opened.
    func restoreURL(for item: BackupListItem, access: ImportFolderAccess) -> URL? {
        guard let opened = ImportAutoBackupScan.open(place: item.backup.place, folder: state.folder) else { return nil }
        access.hold(opened)
        return opened.url.appendingPathComponent(item.backup.name, isDirectory: true)
    }

    /// iPhone/iPad: the Files app at the backup's folder.
    func filesLink(for item: BackupListItem) -> URL? {
        guard let opened = ImportAutoBackupScan.open(place: item.backup.place, folder: state.folder) else { return nil }
        defer { opened.stop() }
        let url = opened.url.appendingPathComponent(item.backup.name, isDirectory: true)
        return URL(string: "shareddocuments://" + url.path(percentEncoded: true))
    }

    #if os(macOS)
    /// Shows the backup's folder in the Finder (its place when the folder isn't there).
    func reveal(_ item: BackupListItem) {
        guard let opened = ImportAutoBackupScan.open(place: item.backup.place, folder: state.folder) else { return }
        defer { opened.stop() }
        let url = opened.url.appendingPathComponent(item.backup.name, isDirectory: true)
        NSWorkspace.shared.activateFileViewerSelecting([ImportAutoBackupJob.isFolder(url) ? url : opened.url])
    }
    #endif
}

/// The list's section, under Automatic Backup.
struct ImportAutoBackupList: View {
    @Environment(AppModel.self) private var app
    /// ImportView's restore flow (nil: no Restore…).
    let onRestore: ((URL) -> Void)?
    let access: ImportFolderAccess

    init(onRestore: ((URL) -> Void)?, access: ImportFolderAccess) {
        self.onRestore = onRestore
        self.access = access
    }

    private var auto: ImportAutoBackup { ImportAutoBackup.shared }

    var body: some View {
        Section {
            if auto.isListed {
                ForEach(auto.list) { item in
                    ImportAutoBackupRow(item: item, onRestore: restoreAction(for: item))
                }
            } else {
                HStack {
                    ProgressView()
                    Text("Looking for backups…").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(Self.title)
                .info(Self.infoTitle, Self.info)
                .onAppear { auto.reloadList() }
        }
    }

    /// Opens the backup's folder (a chosen one stays open) and hands it to the restore preview.
    private func restoreAction(for item: BackupListItem) -> (@MainActor () -> Void)? {
        guard let onRestore, item.isThere else { return nil }
        let access = self.access
        let model = app
        return {
            guard let url = ImportAutoBackup.shared.restoreURL(for: item, access: access) else {
                model.toasts.show("\(item.placeTitle) can't be opened right now", symbol: "exclamationmark.triangle.fill")
                return
            }
            onRestore(url)
        }
    }

    // MARK: Words

    private static var device: String {
        #if os(macOS)
        "Mac"
        #else
        PlatformInfo.isPhone ? "iPhone" : "iPad"
        #endif
    }

    static var title: String { "Backups on This \(device)" }
    static var infoTitle: String { "Backups on this \(device)" }
    static var info: String {
        "The weekly backups this \(device) saved, newest first, with their size and folder. Restore… adds only what Nina "
            + "is missing from that backup, with one Undo. Delete… removes that backup folder for good. "
            + "Backups you saved yourself aren't listed – use Restore from Backup… for those."
    }
}

/// One backup: its date, size and folder, and what can be done with it.
private struct ImportAutoBackupRow: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    let item: BackupListItem
    let onRestore: (@MainActor () -> Void)?
    @State private var confirmDelete = false

    init(item: BackupListItem, onRestore: (@MainActor () -> Void)?) {
        self.item = item
        self.onRestore = onRestore
    }

    private var auto: ImportAutoBackup { ImportAutoBackup.shared }

    var body: some View {
        HStack(spacing: 12) {
            label
            Spacer(minLength: 8)
            actions
        }
        .contextMenu { menuItems }
        .confirmationDialog("Delete This Backup?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Backup", role: .destructive) { auto.delete(item, app: app) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(date)
                if item.isNewest {
                    Text("Latest")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(detail)
                .font(.caption)
                .foregroundStyle(item.presence == .missing ? Color.orange : Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        Menu {
            menuItems
        } label: {
            Label("Actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Actions for the backup of \(date)")
    }

    @ViewBuilder
    private var menuItems: some View {
        if item.isThere {
            if let onRestore {
                Button("Restore…", systemImage: "clock.arrow.circlepath", action: onRestore)
            }
            Button(showTitle, systemImage: "magnifyingglass") { show() }
            Button("Delete…", systemImage: "trash", role: .destructive) { confirmDelete = true }
                .disabled(auto.isRunning)
        } else {
            Button("Remove from List", systemImage: "minus.circle") { auto.removeFromList(item, app: app) }
        }
    }

    /// "7 Jan 2030 at 08:00".
    private var date: String {
        item.backup.created.formatted(date: .abbreviated, time: .shortened)
    }

    /// "12.4 MB · iCloud Drive → Nina", or why it can't be used.
    private var detail: String {
        switch item.presence {
        case .found:
            guard let bytes = item.bytes else { return item.placeTitle }
            return "\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) · \(item.placeTitle)"
        case .missing:
            return "Not in \(item.placeTitle) any more – deleted in \(ImportAutoBackupScan.fileApp)?"
        case .unknown:
            return "\(item.placeTitle) can't be opened right now"
        }
    }

    private var deleteMessage: String {
        "The backup of \(date) is removed from \(item.placeTitle) for good. Your data in Nina stays as it is."
    }

    private var showTitle: String {
        #if os(macOS)
        "Show in Finder"
        #else
        "Show in Files"
        #endif
    }

    private func show() {
        #if os(macOS)
        auto.reveal(item)
        #else
        let model = app
        let place = "\(item.placeTitle) → \(item.backup.name)"
        guard let url = auto.filesLink(for: item) else {
            model.toasts.show("Open the Files app → \(place)", symbol: "folder")
            return
        }
        openURL(url) { accepted in
            Task { @MainActor in
                if !accepted { model.toasts.show("Open the Files app → \(place)", symbol: "folder") }
            }
        }
        #endif
    }
}
