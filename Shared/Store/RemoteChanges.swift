import Foundation
import SwiftData
import CoreData
import BinisoftKit
import NinaCore

extension Notification.Name {
    /// Posted on the main thread for every `NSPersistentStoreRemoteChange` – an import from another
    /// device through iCloud, CloudKit's bookkeeping, this app's own saves – except, on a device that
    /// turned the filter on, the ones that were only this app's own saves (`RemoteChanges`). The
    /// app, the watch and the iPhone's link to the watch refresh on this one.
    static let ninaRemoteChange = Notification.Name("at.binisoft.nina.remoteChange")
}

/// SYNC-8: the store posts `NSPersistentStoreRemoteChange` for every transaction written to it –
/// this app's own saves too (and CloudKit's bookkeeping after an export), not only imports from
/// the other devices. The app already refreshes after its own saves (`ninaDataChanged`,
/// `ModelContext.didSave`), so an own save can cost a second refresh.
///
/// Every store notification is passed on as `.ninaRemoteChange` – the one name the app, the watch
/// and the iPhone's link to the watch listen to. The filter that leaves out the app's own saves is
/// **off unless this device turns it on** (`filterKey`, device-only): it reads the store's history
/// with SwiftData's `fetchHistory`, and that call ends the app instead of throwing when it can't
/// map a change (reported for enums, Codable values and many-to-many relationships; untested here
/// with CloudKit's own records and photos kept in external storage). It would run within seconds of
/// every launch on every device, for a saving of one refresh after a save. So it stays off until it
/// has run on a real device.
///
/// When on: every save of the main context carries this launch's author (`ModelContext.author`).
/// On each notification the history after the newest transaction looked at last is read off the
/// main thread (a `DefaultHistoryToken` as the bookmark), and `.ninaRemoteChange` is posted unless
/// all of it was this launch's own saves or CloudKit's bookkeeping. The rules (`StoreHistoryCheck`,
/// tested in NinaCore) refresh whenever in doubt: the first notification of a launch, any other
/// author, a history that can't be read or doesn't add up. Should reading the history ever end the
/// app, the next launch of the same build doesn't read it again and passes every notification on.
@MainActor
final class RemoteChanges {
    static let shared = RemoteChanges()

    private var container: ModelContainer?
    private var observer: NSObjectProtocol?
    /// The newest transaction looked at (nil until the first notification of this launch).
    private var token: DefaultHistoryToken?
    private var isLooking = false
    private var lookAgain = false
    /// The running look has taken more than `stuckAfter`: notifications pass straight on until it ends.
    private var isStuck = false
    private var lookID = 0
    private var watchdog: Task<Void, Never>?
    private static let stuckAfter: Duration = .seconds(10)
    /// Every notification is passed on without reading the history: the filter is off on this
    /// device (the default), the store isn't kept on disk, or a read was interrupted in this build.
    private var passesEverything = true

    /// Device-only switch for the filter (off when missing). To try it on a Mac, in Terminal:
    /// `defaults write ~/Library/Containers/at.binisoft.nina/Data/Library/Preferences/at.binisoft.nina nina.history.filter -bool YES`,
    /// then quit and open Nina; the App Log ("perf") lists each store change and the verdict.
    /// In Xcode: the launch argument `-nina.history.filter YES`.
    static let filterKey = "nina.history.filter"
    /// Device-only: the build that was reading the history when the app last ended mid-read.
    private static let interruptedKey = "nina.history.interruptedBuild"
    private static let readingKey = "nina.history.reading"

    private static var build: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "0"
    }

    /// Starts passing the store's change notifications on (`.ninaRemoteChange`). Once per process
    /// (`Persistence.shared`). `readsHistory`: the store is kept on disk (not the demo's or an
    /// in-memory fallback) – only then may the filter run, and only when this device turned it on;
    /// then the main context gets this launch's author.
    func start(container: ModelContainer, readsHistory: Bool) {
        guard self.container == nil else { return }
        self.container = container
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Self.readingKey) {
            // The last launch ended while it read the history: don't read it in this build again.
            defaults.set(Self.build, forKey: Self.interruptedKey)
            defaults.set(false, forKey: Self.readingKey)
            AppLog.warning("Store history read was interrupted; passing every store change on", category: "sync")
        }
        let interrupted = defaults.string(forKey: Self.interruptedKey) == Self.build
        passesEverything = !readsHistory || !defaults.bool(forKey: Self.filterKey) || interrupted
        if !passesEverything {
            container.mainContext.author = StoreHistory.ownAuthor
            AppLog.info("Store change filter is on (this device)", category: "sync")
        }
        observer = NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { RemoteChanges.shared.storeChanged() }
        }
    }

    private func storeChanged() {
        if passesEverything {
            NotificationCenter.default.post(name: .ninaRemoteChange, object: nil)
            return
        }
        if isStuck {
            NotificationCenter.default.post(name: .ninaRemoteChange, object: nil)
        }
        guard !isLooking else {
            // Looked at once the running look is done (it may already include this one).
            lookAgain = true
            return
        }
        look()
    }

    private func look() {
        guard let container else { return }
        isLooking = true
        lookAgain = false
        lookID += 1
        let id = lookID
        let saved = token
        UserDefaults.standard.set(true, forKey: Self.readingKey)
        Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) { () -> StoreHistory.Look in
                StoreHistory.look(container: container, after: saved)
            }.value
            self.finish(result)
        }
        // A look should take milliseconds. One that hangs must not hold back a change from elsewhere.
        watchdog?.cancel()
        watchdog = Task { @MainActor in
            try? await Task.sleep(for: Self.stuckAfter)
            guard !Task.isCancelled, self.isLooking, self.lookID == id, !self.isStuck else { return }
            self.isStuck = true
            AppLog.warning("Store history read is slow; refreshing", category: "sync")
            NotificationCenter.default.post(name: .ninaRemoteChange, object: nil)
        }
    }

    private func finish(_ result: StoreHistory.Look) {
        UserDefaults.standard.set(false, forKey: Self.readingKey)
        isLooking = false
        isStuck = false
        watchdog?.cancel()
        watchdog = nil
        let decision = result.decision
        token = decision.token
        if let error = result.error {
            AppLog.warning("Store history not read (\(error)): refreshing", category: "sync")
        }
        let verdict = decision.outcome.needsRefresh ? "refresh" : "own saves, no refresh"
        let others = decision.others.isEmpty ? "" : ", others: " + decision.others.joined(separator: ", ")
        AppLog.debug("Store change: \(decision.looked) transaction(s), \(decision.own) own\(others) · \(verdict)", category: "perf")
        if decision.outcome.needsRefresh {
            NotificationCenter.default.post(name: .ninaRemoteChange, object: nil)
        }
        if lookAgain { look() }
    }
}

/// Reads the store's history in a context of its own (off the main thread) into plain values.
enum StoreHistory {
    /// This launch's author of the main context's saves: unique per launch, so the saves of an
    /// earlier launch or of another process never count as this one's own.
    static let ownAuthor = "nina.app." + String(UUID().uuidString.prefix(8))

    struct Look: Sendable {
        var decision: StoreHistoryCheck.Decision<DefaultHistoryToken>
        var error: String?
    }

    /// The newest transaction, then every transaction after `saved` (oldest first), and the
    /// decision (`StoreHistoryCheck`). Any error: refresh.
    static func look(container: ModelContainer, after saved: DefaultHistoryToken?, now: Date = Date()) -> Look {
        let context = ModelContext(container)
        do {
            let byTimeNewestFirst: [SortDescriptor<DefaultHistoryTransaction>] = [SortDescriptor(\.timestamp, order: .reverse)]
            var newestFirst = HistoryDescriptor<DefaultHistoryTransaction>(predicate: nil, sortBy: byTimeNewestFirst)
            newestFirst.fetchLimit = 1
            let newest = try context.fetchHistory(newestFirst).first.map { transaction in
                (token: transaction.token, time: transaction.timestamp)
            }
            var listed: [(token: DefaultHistoryToken, transaction: StoreHistoryCheck.Transaction)] = []
            if let saved {
                let afterSaved = #Predicate<DefaultHistoryTransaction> { transaction in
                    transaction.token > saved
                }
                var after = HistoryDescriptor<DefaultHistoryTransaction>(predicate: afterSaved, sortBy: [])
                // At most 500 per look: a look that is cut off refreshes (the newest is then missing).
                after.fetchLimit = 500
                for transaction in try context.fetchHistory(after) {
                    // Only another author's changes matter (an own save of a whole import can list thousands).
                    let isOwn = transaction.author == ownAuthor
                    let entities: [String] = isOwn ? [] : transaction.changes.map { change in change.changedPersistentIdentifier.entityName }
                    listed.append((token: transaction.token,
                                   transaction: StoreHistoryCheck.Transaction(author: transaction.author, entities: entities)))
                }
            }
            let decision = StoreHistoryCheck.decide(saved: saved, newest: newest, listed: listed, ownAuthor: ownAuthor, now: now)
            return Look(decision: decision, error: nil)
        } catch {
            return Look(decision: .unreadable, error: error.localizedDescription)
        }
    }
}
