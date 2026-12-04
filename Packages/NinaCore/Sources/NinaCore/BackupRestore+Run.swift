import Foundation
import BinisoftKitCore

// Running a restore (Import & Export → Restore from Backup): when it may run, in which batches it
// is saved, and what its message says.

/// Whether Restore from Backup can add records now without adding what iCloud is still bringing.
/// CloudKit tells records apart by its own ids, not by Nina's uuid: a record restored from a backup
/// while iCloud is still bringing the same record arrives twice and stays twice – every diary entry,
/// weigh-in and food doubled. So while iCloud hasn't finished since Nina opened (a new device, a
/// reinstall) or is catching up after a long break (a Mac asleep for a week), Restore waits;
/// Restore Anyway is there for a device that can't sync. Where nothing syncs (no iCloud, signed
/// out) Restore runs at once. The app plans again from what is here when Restore is tapped.
public enum BackupRestoreReadiness: Equatable, Sendable {
    case ready
    /// iCloud hasn't finished since Nina opened, or is catching up after a long break.
    case waiting
    /// iCloud reports a problem or is unavailable for now: it may bring the same records later.
    case notSyncing

    /// - Parameters:
    ///   - sync: the sync monitor's state for this launch.
    ///   - staleAfter: a sync running this long after the last finished one is catching up.
    public init(_ sync: SyncState, now: Date = Date(), staleAfter: TimeInterval = 300) {
        guard sync.mode.isSynced else {
            self = .ready
            return
        }
        switch sync.account {
        case .noAccount, .restricted:
            // Nothing syncs, so nothing can arrive twice.
            self = .ready
            return
        case .temporarilyUnavailable:
            self = .notSyncing
            return
        case .unknown, .available, .couldNotDetermine:
            break
        }
        if sync.setupError != nil || sync.importError != nil {
            self = .notSyncing
        } else if let last = sync.lastSync {
            self = sync.isSyncing && now.timeIntervalSince(last) > staleAfter ? .waiting : .ready
        } else {
            // No sync finished since Nina opened: still bringing data, unless sending fails (then
            // nothing finishes cleanly, though bringing may work).
            self = sync.exportError != nil ? .notSyncing : .waiting
        }
    }

    public var isReady: Bool { self == .ready }

    /// What the restore section says while it isn't ready.
    public var message: String? {
        switch self {
        case .ready:
            return nil
        case .waiting:
            return "iCloud is still bringing your data to this device. Restore when it's done – anything restored "
                + "before then can show up twice."
        case .notSyncing:
            return "iCloud isn't syncing right now (Settings → iCloud & Data says why). Anything you restore now can "
                + "show up twice once iCloud brings your data."
        }
    }
}

extension BackupRestorePlan {
    /// The inserts in the order they are added, in batches that are saved one after the other:
    /// up to `records` records, or up to `photos` photos (their JPEGs are read and saved per batch,
    /// so a restore never holds them all at once).
    public func batches(records: Int = 500, photos: Int = 10) -> [[BackupRecord]] {
        var result: [[BackupRecord]] = []
        var current: [BackupRecord] = []
        var currentIsPhotos = false
        for record in inserts {
            let isPhoto = record.kind == .photo
            let limit = max(1, isPhoto ? photos : records)
            if !current.isEmpty, isPhoto != currentIsPhotos || current.count >= limit {
                result.append(current)
                current = []
            }
            currentIsPhotos = isPhoto
            current.append(record)
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// The message after a restore: "Restored 1,204 records · goals & plan · 2 photos missing",
    /// "Goals & plan restored", or – when iCloud brought everything meanwhile – "Nothing to restore".
    /// - Parameters:
    ///   - records: records added (without the goals & plan).
    ///   - profile: the backup's goals & plan were added or replaced Nina's.
    ///   - missingPhotos: photos left out because their JPEG wasn't in the backup folder.
    public static func restoredText(records: Int, profile: Bool, missingPhotos: Int) -> String {
        var parts: [String] = []
        if records > 0 {
            parts.append(records == 1 ? "Restored 1 record" : "Restored \(DisplayNumber.grouped(Double(records))) records")
            if profile { parts.append("goals & plan") }
        } else if profile {
            parts.append("Goals & plan restored")
        } else if missingPhotos > 0 {
            parts.append("Nothing restored")
        } else {
            return "Nothing to restore – Nina has everything in this backup"
        }
        if missingPhotos > 0 {
            parts.append(missingPhotos == 1 ? "1 photo missing" : "\(DisplayNumber.grouped(Double(missingPhotos))) photos missing")
        }
        return parts.joined(separator: " · ")
    }
}
