import Foundation
import Testing
@testable import NinaCore

@Suite("Apple Health clean-up survives a failed delete")
struct HealthCleanupTests {
    let noon = Date(timeIntervalSinceReferenceDate: 946_000_000)

    private func record(_ id: String, version: Int = 1, wanted: Bool = true) -> HealthDiarySync.Record {
        HealthDiarySync.Record(id: id, version: version, wanted: wanted)
    }

    @Test func aNewEntryIsWrittenWithoutDeleting() {
        let plan = HealthDiarySync.plan([record("a")], versions: [:])
        #expect(plan.delete.isEmpty)
        #expect(plan.write == [record("a")])
        #expect(plan.forget.isEmpty)
        #expect(HealthDiarySync.plan([record("a")], versions: ["a": 1]) == HealthDiarySync.Plan())
    }

    @Test func anEditDeletesTheOldVersionAndWritesTheNewOneEvenWhenTheDeleteFails() {
        let plan = HealthDiarySync.plan([record("a", version: 2)], versions: ["a": 1])
        #expect(plan.delete == ["a"])
        #expect(plan.write == [record("a", version: 2)])
        #expect(plan.forget.isEmpty)
        // The new version replaces the old one by its sync identifier: nothing is queued.
        #expect(plan.queue(deleteSucceeded: false).isEmpty)
    }

    @Test func aDeletedMealIsQueuedWhenHealthIsLocked() {
        // Trashed on the Mac while the iPhone is locked: Health refuses the delete.
        let plan = HealthDiarySync.plan([record("a", wanted: false)], versions: ["a": 1])
        #expect(plan.delete == ["a"])
        #expect(plan.forget == ["a"])
        #expect(plan.write.isEmpty)
        #expect(plan.queue(deleteSucceeded: false) == ["a"])
        #expect(plan.queue(deleteSucceeded: true).isEmpty)
    }

    @Test func theQueueIsTriedAgainAtTheNextPassUntilHealthConfirms() {
        // Next pass: the ledger forgot the version, the queue remembers the delete.
        let again = HealthDiarySync.plan([record("a", wanted: false)], versions: [:], queued: ["a"])
        #expect(again.delete == ["a"])
        #expect(again.queue(deleteSucceeded: false) == ["a"])
        #expect(again.queue(deleteSucceeded: true).isEmpty)
        // Also once the entry is purged for good and gone from the window.
        let purged = HealthDiarySync.plan([], versions: [:], queued: ["a"])
        #expect(purged.delete == ["a"])
        #expect(purged.queue(deleteSucceeded: false) == ["a"])
    }

    @Test func anEntryDeletedForGoodLeavesHealthAndIsQueuedOnFailure() {
        let plan = HealthDiarySync.plan([record("b")], versions: ["a": 3, "b": 1], gone: ["a"])
        #expect(plan.delete == ["a"])
        #expect(plan.forget == ["a"])
        #expect(plan.write.isEmpty)
        #expect(plan.queue(deleteSucceeded: false) == ["a"])
    }

    @Test func anEntryRestoredWhileQueuedLeavesTheQueueAndIsWrittenAgain() {
        // Deleted (queued, the delete failed), then restored from Recently Deleted.
        let plan = HealthDiarySync.plan([record("a", version: 5)], versions: [:], queued: ["a", "z"])
        #expect(plan.delete == ["a", "z"])
        #expect(plan.write == [record("a", version: 5)])
        // A later delete of the queue must never take out the samples written now.
        #expect(plan.queue(deleteSucceeded: false) == ["z"])
    }

    @Test func eachIdIsDeletedOnce() {
        let plan = HealthDiarySync.plan([record("a", wanted: false)], versions: ["a": 1], gone: ["a"], queued: ["a"])
        #expect(plan.delete == ["a"])
        #expect(plan.queue(deleteSucceeded: false) == ["a"])
    }

    @Test func theQueueKeepsEachItemOnceAndAtMostTheLimit() {
        var cleanup = HealthCleanup()
        #expect(cleanup.isEmpty)
        cleanup.add(entries: ["a", "b"], water: ["w"])
        cleanup.add(entries: ["b", "c"], weights: [.init(kilograms: 74.2, time: noon), .init(kilograms: 74.2, time: noon)])
        #expect(cleanup.entries == ["a", "b", "c"])
        #expect(cleanup.water == ["w"])
        #expect(cleanup.weights.count == 1)
        cleanup.add(entries: (0..<(HealthCleanup.limit + 10)).map { "x\($0)" })
        #expect(cleanup.entries.count == HealthCleanup.limit)
        #expect(cleanup.entries.last == "x\(HealthCleanup.limit + 9)")
    }

    @Test func theQueueOutlivesAnOlderLedgerFile() throws {
        let cleanup = HealthCleanup(entries: ["a"], water: ["w"], weights: [.init(kilograms: 70, time: noon)])
        let data = try JSONEncoder().encode(cleanup)
        #expect(try JSONDecoder().decode(HealthCleanup.self, from: data) == cleanup)
    }

    @Test func aQueuedWeighInSampleThatIsWantedAgainIsNotDeleted() {
        let queued = [HealthCleanup.Weight(kilograms: 74.2, time: noon), HealthCleanup.Weight(kilograms: 75.0, time: noon.addingTimeInterval(86_400))]
        let restored = HealthWeightSync.Item(id: "a", kilograms: 74.2, time: noon, version: 9)
        #expect(HealthCleanup.weightsToDelete(queued, wanted: [restored]) == [queued[1]])
        // A trashed or imported weigh-in doesn't keep its sample.
        let trashed = HealthWeightSync.Item(id: "a", kilograms: 74.2, time: noon, version: 9, isDeleted: true)
        #expect(HealthCleanup.weightsToDelete(queued, wanted: [trashed]) == queued)
    }

    // MARK: Active energy

    @Test func aFailedReadNeverCarriesYesterdaysActiveEnergyIntoToday() throws {
        let yesterday = try #require(DayKey("2030-03-13"))
        let today = try #require(DayKey("2030-03-14"))
        let read = ActiveEnergyReading().updated(read: 640, on: yesterday)
        #expect(read.value(on: yesterday) == 640)
        #expect(read.value(on: today) == 0)
        // The iPhone is locked at the day start: the read fails.
        let failed = read.updated(read: nil, on: today)
        #expect(failed.value(on: today) == 0)
        #expect(failed.day == today)
    }

    @Test func aFailedReadKeepsTheSameDaysValue() throws {
        let today = try #require(DayKey("2030-03-14"))
        let read = ActiveEnergyReading().updated(read: 210, on: today)
        #expect(read.updated(read: nil, on: today).value(on: today) == 210)
        #expect(read.updated(read: 260, on: today).value(on: today) == 260)
        #expect(read.updated(read: -5, on: today).value(on: today) == 0)
        #expect(read.updated(read: .nan, on: today).value(on: today) == 0)
    }
}

@Suite("Water amounts are bounded")
struct WaterAmountTests {
    @Test func onlyARealAmountOfWaterCounts() {
        #expect(WaterAmount.isValid(250))
        #expect(WaterAmount.isValid(1))
        #expect(WaterAmount.isValid(5000))
        #expect(!WaterAmount.isValid(0))
        #expect(!WaterAmount.isValid(-250))
        #expect(!WaterAmount.isValid(5001))
        #expect(!WaterAmount.isValid(.nan))
        #expect(!WaterAmount.isValid(.infinity))
    }

    @Test func aLinkOrShortcutAmountIsParsedAndChecked() {
        #expect(WaterAmount.parse("250") == 250)
        #expect(WaterAmount.parse(" 330 ") == 330)
        #expect(WaterAmount.parse("-250") == nil)
        #expect(WaterAmount.parse("nan") == nil)
        #expect(WaterAmount.parse("inf") == nil)
        #expect(WaterAmount.parse("1e9") == nil)
        #expect(WaterAmount.parse("0") == nil)
        #expect(WaterAmount.parse("lots") == nil)
        #expect(WaterAmount.parse("") == nil)
    }
}

@Suite("The trash waits for iCloud")
struct TrashSweepTimingTests {
    @Test func aStoreOnThisDeviceOnlyEmptiesTheTrashAtOnce() {
        #expect(TrashSweepTiming.mayPurge(synced: false, account: .unknown, importSucceeded: false))
    }

    @Test func aSyncedStoreWaitsForASuccessfulImport() {
        #expect(!TrashSweepTiming.mayPurge(synced: true, account: .unknown, importSucceeded: false))
        #expect(!TrashSweepTiming.mayPurge(synced: true, account: .available, importSucceeded: false))
        #expect(!TrashSweepTiming.mayPurge(synced: true, account: .temporarilyUnavailable, importSucceeded: false))
        #expect(!TrashSweepTiming.mayPurge(synced: true, account: .couldNotDetermine, importSucceeded: false))
        #expect(TrashSweepTiming.mayPurge(synced: true, account: .available, importSucceeded: true))
    }

    @Test func withoutAnICloudAccountNothingCanComeBackFromElsewhere() {
        #expect(TrashSweepTiming.mayPurge(synced: true, account: .noAccount, importSucceeded: false))
        #expect(TrashSweepTiming.mayPurge(synced: true, account: .restricted, importSucceeded: false))
    }
}

@Suite("Planned-meal notification actions confirm the live entries")
struct PlannedNotificationTargetTests {
    let created = Date(timeIntervalSinceReferenceDate: 946_000_000)

    private func item(_ id: String, key: String = "", status: EntryStatus = .planned, trashed: Bool = false) -> PlanSchedule.Item {
        PlanSchedule.Item(id: id, key: key, status: status.rawValue, createdAt: created, isTrashed: trashed)
    }

    @Test func theLiveNamedEntriesCount() {
        let named = [item("a"), item("b")]
        #expect(PlanSchedule.notificationTargets(named: named, day: named) == ["a", "b"])
    }

    @Test func aTrashedCopyIsReplacedByTheLiveCopyWithItsPlanKey() {
        // The duplicate clean-up trashed this device's copy and kept the iPad's.
        let named = [item("a", key: "r1|2030-03-14", trashed: true), item("b", key: "r1|2030-03-14", trashed: true)]
        let day = named + [
            item("c", key: "r1|2030-03-14"), item("d", key: "r1|2030-03-14"),
            item("e", key: "r2|2030-03-14"), item("f", key: "r1|2030-03-14", status: .eaten),
        ]
        #expect(PlanSchedule.notificationTargets(named: named, day: day) == ["c", "d"])
    }

    @Test func nothingLiveLeftMeansNothingToConfirm() {
        let named = [item("a", trashed: true)]
        #expect(PlanSchedule.notificationTargets(named: named, day: named + [item("x")]).isEmpty)
        #expect(PlanSchedule.notificationTargets(named: [], day: []).isEmpty)
    }

    @Test func eachEntryOnce() {
        let named = [item("a", key: "k"), item("b", key: "k", trashed: true)]
        #expect(PlanSchedule.notificationTargets(named: named, day: named) == ["a"])
    }
}
