import Foundation
import Testing
@testable import NinaCore

// SYNC-8: the app's own saves come back as "the store changed" notifications; the history tells
// them apart from changes made elsewhere. A missed refresh is worse than an extra one, so every
// doubt refreshes. Tokens are plain numbers here; authors and entities are made up.

@Suite("Own saves vs. changes from elsewhere")
struct StoreHistoryCheckTests {
    typealias T = StoreHistoryCheck.Transaction
    static let own = "nina.app.TEST1234"
    static let now = Date(timeIntervalSinceReferenceDate: 946_684_800) // 2030-01-01

    static func mine(_ entities: String...) -> T { T(author: own, entities: entities) }
    static func cloudImport(_ entities: String...) -> T { T(author: "NSCloudKitMirroringDelegate.import", entities: entities) }

    func decide(saved: Int?, newest: Int?, newestAge: TimeInterval = 1,
                _ listed: [(token: Int, transaction: T)]) -> StoreHistoryCheck.Decision<Int> {
        StoreHistoryCheck.decide(saved: saved, newest: newest.map { (token: $0, time: Self.now.addingTimeInterval(-newestAge)) },
                                 listed: listed, ownAuthor: Self.own, now: Self.now)
    }

    @Test func ownSavesAloneNeedNoRefresh() {
        let decision = decide(saved: 10, newest: 12, [(11, Self.mine("LogEntry")), (12, Self.mine("WaterLog", "LogEntry"))])
        #expect(decision.outcome == .ownOnly)
        #expect(decision.token == 12)
        #expect(decision.looked == 2)
        #expect(decision.own == 2)
    }

    @Test func anImportFromAnotherDeviceRefreshes() {
        let decision = decide(saved: 10, newest: 13, [(11, Self.mine("LogEntry")),
                                                      (12, Self.cloudImport("NSCKRecordMetadata", "WeightEntry")),
                                                      (13, Self.mine("DayMark"))])
        #expect(decision.outcome == .fromElsewhere)
        #expect(decision.outcome.needsRefresh)
        #expect(decision.token == 13)
    }

    @Test func cloudKitBookkeepingAloneNeedsNoRefresh() {
        let export = T(author: "NSCloudKitMirroringDelegate.export", entities: ["NSCKRecordMetadata", "NSCKRecordZoneMetadata"])
        let decision = decide(saved: 10, newest: 12, [(11, Self.mine("Food")), (12, export)])
        #expect(decision.outcome == .ownOnly)
        #expect(decision.token == 12)
    }

    @Test func cloudKitSendingOrSettingUpWithoutChangesNeedsNoRefresh() {
        let export = T(author: "NSCloudKitMirroringDelegate.export", entities: [])
        let setup = T(author: "NSCloudKitMirroringDelegate.setup", entities: [])
        let decision = decide(saved: 10, newest: 13, [(11, Self.mine("LogEntry")), (12, export), (13, setup)])
        #expect(decision.outcome == .ownOnly)
        #expect(decision.token == 13)
        #expect(decision.others == ["NSCloudKitMirroringDelegate.export", "NSCloudKitMirroringDelegate.setup"])
        // Any other CloudKit work without listed changes (a reset, an import) refreshes, and so
        // does an export that lists a real record.
        for other in [T(author: "NSCloudKitMirroringDelegate.reset", entities: []),
                      T(author: "NSCloudKitMirroringDelegate.import", entities: []),
                      T(author: "NSCloudKitMirroringDelegate.export", entities: ["LogEntry"])] {
            #expect(decide(saved: 10, newest: 11, [(11, other)]).outcome == .fromElsewhere, "\(other)")
        }
    }

    @Test func otherAuthorsAreNamedOnceForTheLog() {
        let decision = decide(saved: 1, newest: 5, [(2, Self.mine("LogEntry")), (3, Self.cloudImport("Food")),
                                                    (4, T(author: nil, entities: ["Food"])), (5, Self.cloudImport("Recipe"))])
        #expect(decision.others == ["NSCloudKitMirroringDelegate.import", "none"])
        #expect(decision.own == 1)
        #expect(decision.looked == 4)
    }

    @Test func anyOtherAuthorOrNoneCountsAsElsewhere() {
        // No author (another context or process), an earlier launch's author, or no listed changes.
        for other in [T(author: nil, entities: ["Recipe"]), T(author: "nina.app.EARLIER1", entities: ["LogEntry"]),
                      T(author: "NSCloudKitMirroringDelegate.import", entities: []), T(author: nil, entities: [])] {
            let decision = decide(saved: 5, newest: 6, [(6, other)])
            #expect(decision.outcome == .fromElsewhere, "\(other)")
            #expect(decision.token == 6)
        }
        // One real change among bookkeeping is enough.
        #expect(decide(saved: 5, newest: 6, [(6, Self.cloudImport("NSCKRecordMetadata", "NinaProfile"))]).outcome == .fromElsewhere)
    }

    @Test func nothingNewNeedsNoRefresh() {
        // A second notification for a transaction an earlier look already took in.
        let decision = decide(saved: 20, newest: 20, [])
        #expect(decision.outcome == .ownOnly)
        #expect(decision.token == 20)
    }

    @Test func theFirstLookRefreshesAndSetsTheBookmark() {
        let decision = decide(saved: nil, newest: 40, [])
        #expect(decision.outcome == .unsure)
        #expect(decision.outcome.needsRefresh)
        #expect(decision.token == 40)
        // A "newest" from long ago: the history wasn't read newest first – no bookmark, refresh.
        let old = decide(saved: nil, newest: 3, newestAge: 3 * 86_400, [])
        #expect(old.outcome == .unsure)
        #expect(old.token == nil)
    }

    @Test func aHistoryThatDoesNotAddUpRefreshes() {
        // Newer transactions exist, but the read after the bookmark found none (or not the newest:
        // cut off): refresh, and take the newest as the bookmark.
        let empty = decide(saved: 10, newest: 15, [])
        #expect(empty.outcome == .unsure)
        #expect(empty.token == 15)
        let cutOff = decide(saved: 10, newest: 15, [(11, Self.mine("LogEntry")), (12, Self.mine("LogEntry"))])
        #expect(cutOff.outcome == .unsure)
        #expect(cutOff.token == 15)
        // The newest older than the bookmark: set it again next time.
        let backwards = decide(saved: 10, newest: 4, [])
        #expect(backwards.outcome == .unsure)
        #expect(backwards.token == nil)
        // A transaction at or before the bookmark among the ones "after" it.
        let unfiltered = decide(saved: 10, newest: 11, [(9, Self.mine("LogEntry")), (11, Self.mine("LogEntry"))])
        #expect(unfiltered.outcome == .unsure)
        #expect(unfiltered.token == 11)
        // No transaction at all: keep the bookmark and refresh.
        let none = decide(saved: 10, newest: nil, [])
        #expect(none.outcome == .unsure)
        #expect(none.token == 10)
    }

    @Test func aTransactionAfterTheNewestReadIsIncluded() {
        // One more save landed between reading the newest and reading the list.
        let decision = decide(saved: 10, newest: 11, [(11, Self.mine("LogEntry")), (12, Self.cloudImport("LogEntry"))])
        #expect(decision.outcome == .fromElsewhere)
        #expect(decision.token == 12)
        let quiet = decide(saved: 10, newest: 10, [(11, Self.mine("LogEntry"))])
        #expect(quiet.outcome == .ownOnly)
        #expect(quiet.token == 11)
    }

    @Test func aRemoteChangeIsNeverSkippedOverManyLooks() {
        // Random looks: whenever a transaction from elsewhere arrives after the bookmark, the look
        // that first sees it refreshes, or an earlier refresh already covered it.
        var generator = SeededGenerator(seed: 11)
        for _ in 0..<300 {
            var saved: Int? = nil
            var committed: [(token: Int, transaction: T)] = []
            var refreshedThrough = 0 // every transaction up to this token is covered by a refresh
            var next = 1
            for _ in 0..<12 {
                // Some new transactions, some from elsewhere.
                for _ in 0..<Int.random(in: 0...3, using: &generator) {
                    let elsewhere = Int.random(in: 0..<4, using: &generator) == 0
                    committed.append((next, elsewhere ? Self.cloudImport("LogEntry") : Self.mine("LogEntry")))
                    next += 1
                }
                guard let newest = committed.last?.token else { continue }
                let listed = saved.map { mark in committed.filter { $0.token > mark } } ?? []
                let decision = decide(saved: saved, newest: newest, listed)
                if decision.outcome.needsRefresh {
                    refreshedThrough = newest
                } else {
                    // Skipped: nothing from elsewhere may lie after the last refresh.
                    let missed = committed.filter { $0.token > refreshedThrough && $0.transaction.author != Self.own }
                    #expect(missed.isEmpty)
                }
                saved = decision.token
            }
        }
    }
}
