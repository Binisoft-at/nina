import Foundation
import Testing
@testable import NinaCore

@Suite("Watch coach tiles: open, handled, the weigh-in on top")
struct WatchCoachTilesTests {
    private let day = DayKey("2030-01-07")!

    private func weighIn(_ state: CoachBoard.StripItem.State = .open) -> CoachBoard.StripItem {
        CoachBoard.StripItem(id: "weighIn", kind: .weighIn, title: "Weigh in", symbol: "scalemass", state: state, action: .weighIn)
    }

    private func tape(_ state: CoachBoard.StripItem.State = .open) -> CoachBoard.StripItem {
        let due = BodyDueItem(kind: .weekly, dueDay: day, sites: [.waist])
        return CoachBoard.StripItem(id: "body.weekly", kind: .body, title: due.title, state: state, action: .measure(due))
    }

    private func full() -> CoachBoard.StripItem {
        let due = BodyDueItem(kind: .full, dueDay: day, sites: [.waist, .hip])
        return CoachBoard.StripItem(id: "body.full", kind: .body, title: due.title, action: .measure(due))
    }

    private func check(_ id: String, _ state: CoachBoard.StripItem.State = .open) -> CoachBoard.StripItem {
        CoachBoard.StripItem(id: "check.\(id)", kind: .check, title: id.capitalized, emoji: "💊", state: state, action: .check(id))
    }

    @Test func progressCountsDoneAndNotToday() {
        let tiles = [weighIn(.done), check("creatine", .skipped), check("walk"), check("stretch")]
        let counts = WatchCoach.progress(tiles)
        #expect(counts.handled == 2)
        #expect(counts.total == 4)
        #expect(WatchCoach.progressText(tiles) == "2 of 4 done")
        #expect(WatchCoach.progressText(tiles, spoken: true) == "Today's checks, 2 of 4 done")
        #expect(WatchCoach.progress([]).total == 0)
    }

    @Test func theNextOpenTileAndCheck() {
        let tiles = [weighIn(), tape(), check("creatine", .done), check("walk")]
        #expect(WatchCoach.nextOpen(tiles)?.id == "weighIn")
        #expect(WatchCoach.nextOpenCheck(tiles)?.id == "check.walk")
        #expect(WatchCoach.openChecks(tiles) == 1)
        #expect(WatchCoach.nextOpen([full(), check("walk", .done)]) == nil)
        #expect(WatchCoach.nextOpenCheck([weighIn(), tape()]) == nil)
    }

    @Test func theOpenWeighInGoesOnTop() {
        let tiles = [weighIn(), check("creatine")]
        #expect(WatchCoach.weighInOpen(tiles))
        #expect(WatchCoach.gridTiles(tiles).map(\.id) == ["check.creatine"])
        // Done this morning: it stays a tile (a tap weighs in again).
        let done = [weighIn(.done), check("creatine")]
        #expect(!WatchCoach.weighInOpen(done))
        #expect(WatchCoach.gridTiles(done).map(\.id) == ["weighIn", "check.creatine"])
    }
}
