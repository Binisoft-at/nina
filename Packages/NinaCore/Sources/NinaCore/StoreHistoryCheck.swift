import Foundation

/// Whether a "the store changed" notification (`NSPersistentStoreRemoteChange`) brought anything
/// from elsewhere – another device through iCloud, another process – or only this app's own saves.
///
/// The store posts that notification for every transaction written to it: this app's own saves
/// too, and CloudKit's bookkeeping after an export. The app already refreshes after its own saves
/// (NinaStore's `ninaDataChanged` and `ModelContext.didSave`), so a second full refresh for them
/// is wasted. The app's main context writes with its own author (`ModelContext.author`, unique per
/// launch), and the app reads the store's history (SwiftData `fetchHistory`) after the newest
/// transaction it looked at last. This type makes the decision from plain values (tokens and
/// authors), so the rules are tested here; `RemoteChanges` in the app reads the history.
///
/// The rules never skip what could be a change from elsewhere – when unsure, refresh:
/// - the first look of a launch refreshes (it only sets the bookmark);
/// - a transaction by another author refreshes, unless every change in it is CloudKit's own
///   bookkeeping (entities named `NSCK…`); one that lists no changes refreshes too, unless CloudKit
///   wrote it while sending this device's changes or setting up (`bookkeepingAuthors`), which never
///   changes a record;
/// - a history that doesn't add up (the newest transaction older than the bookmark, or missing
///   from the transactions read after it, or one of those not after it) refreshes and sets the
///   bookmark again, so a broken or cut-off read can never hide a change;
/// - an error reading the history refreshes (the app passes `.unsure` itself).
public enum StoreHistoryCheck {
    /// One transaction of the store's history as plain values.
    public struct Transaction: Equatable, Sendable {
        /// The author of the context that wrote it (nil: none set – CloudKit's import names its own).
        public var author: String?
        /// The entity names of the records it changed (empty when the history listed none).
        public var entities: [String]

        public init(author: String?, entities: [String]) {
            self.author = author
            self.entities = entities
        }
    }

    public enum Outcome: Equatable, Sendable {
        /// Nothing new, or only this app's own saves and CloudKit's bookkeeping: no refresh.
        case ownOnly
        /// A change from another device or process: refresh.
        case fromElsewhere
        /// The first look, or the history couldn't be read or didn't add up: refresh to be safe.
        case unsure

        public var needsRefresh: Bool { self != .ownOnly }
    }

    public struct Decision<Token: Comparable> {
        public var outcome: Outcome
        /// The bookmark for the next look: the newest transaction looked at (nil: set it again next
        /// time, which refreshes then too).
        public var token: Token?
        /// How many transactions were looked at, and how many of them were the app's own.
        public var looked: Int
        public var own: Int
        /// The other authors among them, once each ("none" for a transaction without one), for
        /// the App Log.
        public var others: [String]

        public init(outcome: Outcome, token: Token?, looked: Int = 0, own: Int = 0, others: [String] = []) {
            self.outcome = outcome
            self.token = token
            self.looked = looked
            self.own = own
            self.others = others
        }

        /// The history couldn't be read: refresh, and set the bookmark again next time.
        public static var unreadable: Decision { Decision(outcome: .unsure, token: nil) }
    }

    /// The newest transaction must be at most this old to be the first bookmark (seconds): the
    /// notification that made the app look was just posted for a new one, so an older "newest"
    /// means the history wasn't read newest first, and the next look would read all of it.
    public static let recentEnough: TimeInterval = 15 * 60

    /// CloudKit's own records in the store (NSCKRecordMetadata, NSCKRecordZoneMetadata …), written
    /// after an export or with an import: never something the app shows.
    public static func isBookkeeping(_ entity: String) -> Bool {
        entity.hasPrefix("NSCK")
    }

    /// CloudKit's authors for sending this device's changes and for setting up: their
    /// transactions never change a record the app shows. (Its import, which does, has its own.)
    public static let bookkeepingAuthors: Set<String> = ["NSCloudKitMirroringDelegate.export", "NSCloudKitMirroringDelegate.setup"]

    /// Whether `transactions` hold anything from elsewhere (`ownAuthor`: this launch's own author).
    public static func outcome(of transactions: [Transaction], ownAuthor: String) -> Outcome {
        for transaction in transactions where transaction.author != ownAuthor {
            if transaction.entities.isEmpty {
                guard let author = transaction.author, bookkeepingAuthors.contains(author) else { return .fromElsewhere }
            } else if transaction.entities.contains(where: { !isBookkeeping($0) }) {
                return .fromElsewhere
            }
        }
        return .ownOnly
    }

    /// The authors other than `ownAuthor`, once each, in order.
    static func otherAuthors(_ transactions: [Transaction], ownAuthor: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for transaction in transactions where transaction.author != ownAuthor {
            let name = transaction.author ?? "none"
            if seen.insert(name).inserted { result.append(name) }
        }
        return result
    }

    /// The decision after one look.
    /// - Parameters:
    ///   - saved: the bookmark from the last look (nil: the first look of this launch).
    ///   - newest: the newest transaction in the store, read first (nil: none found), and when it was written.
    ///   - listed: the transactions read after `saved`, oldest first (empty when `saved` is nil).
    ///   - now: the time of the look.
    public static func decide<Token: Comparable>(saved: Token?, newest: (token: Token, time: Date)?,
                                                 listed: [(token: Token, transaction: Transaction)],
                                                 ownAuthor: String, now: Date = Date()) -> Decision<Token> {
        let own = listed.filter { $0.transaction.author == ownAuthor }.count
        let others = otherAuthors(listed.map(\.transaction), ownAuthor: ownAuthor)
        guard let newest else {
            // A notification without any transaction in the store: nothing adds up.
            return Decision(outcome: .unsure, token: saved, looked: listed.count, own: own, others: others)
        }
        guard let saved else {
            // The first look: set the bookmark when the newest transaction really is new.
            let isRecent = now.timeIntervalSince(newest.time) < recentEnough
            return Decision(outcome: .unsure, token: isRecent ? newest.token : nil, looked: listed.count, own: own, others: others)
        }
        let latest = listed.map(\.token).max()
        let addsUp = newest.token >= saved
            && listed.allSatisfy { $0.token > saved }
            && (newest.token == saved || listed.contains { $0.token == newest.token })
        guard addsUp else {
            // Refresh now and set the bookmark again from what is newest.
            let fresh = [newest.token, latest].compactMap { $0 }.max()
            return Decision(outcome: .unsure, token: fresh.flatMap { $0 > saved ? $0 : nil }, looked: listed.count, own: own,
                            others: others)
        }
        let outcome = outcome(of: listed.map(\.transaction), ownAuthor: ownAuthor)
        return Decision(outcome: outcome, token: max(saved, latest ?? saved), looked: listed.count, own: own, others: others)
    }
}

extension StoreHistoryCheck.Decision: Sendable where Token: Sendable {}
extension StoreHistoryCheck.Decision: Equatable {}
