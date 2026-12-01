import Foundation

// The list of this device's automatic backups (Import & Export → Automatic Backup → Backups on
// this device): newest first, where each one is, whether it is still there and how big it is.
// The app looks into the folders off the main thread (`BackupFolderScan`); the order, the place
// names and what deleting one does to the schedule are here.

/// What a folder that should hold automatic backups showed when the app looked into it.
public struct BackupFolderScan: Equatable, Sendable {
    /// The names a listing of the folder gave (iCloud Drive lists a folder it hasn't downloaded
    /// yet as ".Name.icloud").
    public var names: [String]
    /// The size in bytes of each backup folder that could be measured, by the backup's name.
    public var sizes: [String: Int64]

    public init(names: [String], sizes: [String: Int64] = [:]) {
        self.names = names
        self.sizes = sizes
    }
}

/// One automatic backup in the list.
public struct BackupListItem: Equatable, Sendable, Identifiable {
    public enum Presence: Equatable, Sendable {
        /// The folder is there.
        case found
        /// Its place could be looked into, but the folder is gone (deleted in Files or the Finder).
        case missing
        /// Its place couldn't be opened (a chosen folder that is gone or on a drive that isn't
        /// connected): nothing is known.
        case unknown
    }

    public var backup: BackupAutoState.Made
    /// Where it is, as the person finds it ("On My iPhone → Nina", "iCloud Drive → Nina").
    public var placeTitle: String
    public var presence: Presence
    /// Its size in bytes, when it could be measured.
    public var bytes: Int64?
    /// The newest automatic backup of this device.
    public var isNewest: Bool

    public init(backup: BackupAutoState.Made, placeTitle: String, presence: Presence, bytes: Int64? = nil, isNewest: Bool = false) {
        self.backup = backup
        self.placeTitle = placeTitle
        self.presence = presence
        self.bytes = bytes
        self.isNewest = isNewest
    }

    public var id: String { backup.place + "\n" + backup.name }
    /// Restore…, Show in Files/Finder and Delete need the folder: only for one that is there.
    public var isThere: Bool { presence == .found }
}

extension BackupSchedule {
    /// This device's automatic backups, newest first, each with where it is and whether it is
    /// still there. `scans`: what each place (`Made.place`) showed; a place without a scan
    /// couldn't be opened. `ownFolderTitle`: how Nina's own folder is shown on this device.
    public static func list(_ state: BackupAutoState, scans: [String: BackupFolderScan], ownFolderTitle: String) -> [BackupListItem] {
        let sorted = state.made.sorted { lhs, rhs in
            lhs.created != rhs.created ? lhs.created > rhs.created : lhs.name > rhs.name
        }
        return sorted.enumerated().map { index, backup in
            let title = placeTitle(of: backup.place, in: state, ownFolderTitle: ownFolderTitle)
            guard let scan = scans[backup.place] else {
                return BackupListItem(backup: backup, placeTitle: title, presence: .unknown, isNewest: index == 0)
            }
            let found = isListed(backup.name, in: scan.names)
            return BackupListItem(backup: backup, placeTitle: title, presence: found ? .found : .missing,
                                  bytes: found ? scan.sizes[backup.name] : nil, isNewest: index == 0)
        }
    }

    /// How a place is shown: Nina's own folder, the chosen folder's title, or – for a folder that
    /// is no longer the chosen one – a title made from its path.
    public static func placeTitle(of place: String, in state: BackupAutoState, ownFolderTitle: String) -> String {
        if place == BackupAutoState.appFolder { return ownFolderTitle }
        if let folder = state.folder, folder.id == place { return folder.title }
        return placeTitle(path: place)
    }

    /// Whether a folder listing has the backup `name` – also as iCloud Drive's ".Name.icloud",
    /// and without case, like the file systems.
    public static func isListed(_ name: String, in names: [String]) -> Bool {
        let wanted = name.lowercased()
        return names.contains { listedName($0).lowercased() == wanted }
    }

    /// Whether `name` is one folder right inside a backups place – not a path ("a/b"), "." or
    /// ".." – so deleting it never reaches anything outside that place.
    public static func isFolderName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\0")
    }

    /// Whether "Delete…" in the list may remove the folder named like `backup`: a plain folder
    /// name, and its manifest.json says it is that backup (the same time of writing). When the
    /// manifest can't be read (iCloud Drive hasn't downloaded it yet), the folder must still list
    /// one (`folderNames`: what is in the folder): a folder of that name without a manifest isn't
    /// a Nina backup and stays.
    public static func mayDelete(_ backup: BackupAutoState.Made, manifestData: Data?, folderNames: [String]) -> Bool {
        guard isFolderName(backup.name) else { return false }
        if let manifestData { return isSameBackup(backup, manifestData: manifestData) }
        return isListed(NinaBackup.manifestName, in: folderNames)
    }
}

extension BackupAutoState {
    /// A backup the person deleted from the list, or one that is gone and taken off it. When it
    /// was the last backup, the last backup is now the newest one left – with none left, the next
    /// one is due (once the 6 hours after the latest try have passed).
    public mutating func removed(_ backup: Made) {
        let wasLast = lastSuccess.map { abs($0.timeIntervalSince(backup.created)) < 1 } ?? false
        forget([backup])
        guard wasLast else { return }
        lastSuccess = made.map(\.created).max()
    }
}
