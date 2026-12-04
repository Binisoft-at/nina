import Foundation
import BinisoftKitCore

/// When a launch may empty the trash for good (`NinaStore.purgeExpired`, once a day). A device
/// that was off for weeks must first hear from iCloud: the record another device brought back
/// from Recently Deleted meanwhile would otherwise be deleted for good here – and that delete
/// would reach every device. So a synced store waits for this launch's first successful iCloud
/// import; there is no "a minute without one" fallback for the purge. Where nothing syncs –
/// a store on this device only, or no iCloud account (signed out, restricted) – nothing can come
/// back from elsewhere, and the trash is emptied right away.
public enum TrashSweepTiming {
    /// - Parameters:
    ///   - synced: the store syncs with iCloud (`StorageMode.isSynced`).
    ///   - account: what CloudKit says about the iCloud account (`.unknown` before it was asked).
    ///   - importSucceeded: an iCloud import finished without an error in this launch.
    public static func mayPurge(synced: Bool, account: ICloudAccount, importSucceeded: Bool) -> Bool {
        guard synced else { return true }
        if importSucceeded { return true }
        switch account {
        case .noAccount, .restricted: return true
        default: return false
        }
    }
}
