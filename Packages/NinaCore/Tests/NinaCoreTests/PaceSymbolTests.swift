import Foundation
import Testing
@testable import NinaCore

// One symbol per pace state on every surface: the weight status, the check-in's verdict, the
// status line and the snapshots' words all agree.

@Suite("Pace symbol")
struct PaceSymbolTests {
    @Test func slowerIsTheSameEverywhere() {
        let fromStatus = PaceSymbol(WeightSignal.Status.slower)
        let fromVerdict = PaceSymbol(CheckInVerdict.slower)
        let fromWord = PaceSymbol(word: "Slower than planned")
        #expect(fromStatus == fromVerdict)
        #expect(fromWord == fromStatus)
        #expect(fromStatus.symbol == "tortoise.fill")
        #expect(fromStatus.label == "Slower than planned")
        #expect(fromStatus.tone == .outside)
        #expect(fromStatus.isOutside)
    }

    @Test func fasterIsTheSameEverywhere() {
        #expect(PaceSymbol(WeightSignal.Status.faster) == PaceSymbol(CheckInVerdict.faster))
        #expect(PaceSymbol(word: "Faster than planned")?.symbol == "hare.fill")
    }

    @Test func everyVerdictAndStatusHasOne() {
        for verdict in CheckInVerdict.allCases {
            let shown = PaceSymbol(verdict)
            #expect(shown.label == verdict.title)
            #expect(!shown.symbol.isEmpty)
        }
        for status in WeightSignal.Status.allCases {
            #expect(PaceSymbol(status).label == status.title)
            #expect(PaceSymbol(CheckInVerdict(status)) == PaceSymbol(status))
        }
    }

    @Test func offTrackWinsOverTheSide() {
        #expect(PaceSymbol(.slower, offTrack: true).state == .offTrack)
        #expect(PaceSymbol(.faster, offTrack: true).state == .offTrack)
        // In range is never off track.
        #expect(PaceSymbol(.inRange, offTrack: true).state == .onTrack)
        #expect(PaceSymbol(CheckInVerdict.offTarget).tone == .alert)
        #expect(PaceSymbol(word: "Off track")?.state == .offTrack)
    }

    @Test func statusLines() {
        let day = DayKey(year: 2030, month: 1, day: 21)
        #expect(PaceSymbol(WeightSignal.StatusLine(state: .status(.inRange), day: day)).state == .onTrack)
        #expect(PaceSymbol(WeightSignal.StatusLine(state: .offTrack, day: day)).state == .offTrack)
        #expect(PaceSymbol(WeightSignal.StatusLine(state: .newTargets(since: day, firstLook: day), day: day)).state == .newTargets)
        #expect(PaceSymbol(WeightSignal.StatusLine(state: .paused(since: day, until: nil), day: day)).symbol == "pause.circle.fill")
    }

    @Test func snapshotWords() {
        #expect(PaceSymbol(word: "In range")?.state == .onTrack)
        #expect(PaceSymbol(word: "in range")?.state == .onTrack)
        #expect(PaceSymbol(word: "Gathering data")?.state == .gathering)
        #expect(PaceSymbol(word: "New targets")?.state == .newTargets)
        #expect(PaceSymbol(word: "New targets since Tue · first look Mon 21 Jan")?.state == .newTargets)
        #expect(PaceSymbol(word: "Paused · until 12 Feb")?.state == .paused)
        #expect(PaceSymbol(word: "Review")?.state == .review)
        #expect(PaceSymbol(word: nil) == nil)
        #expect(PaceSymbol(word: "") == nil)
        #expect(PaceSymbol(word: "Something new") == nil)
    }

    @Test func plainTrends() {
        #expect(PaceSymbol.trend(kilograms: 0.3).state == .gaining)
        #expect(PaceSymbol.trend(kilograms: -0.2).symbol == "arrow.down.right")
        #expect(PaceSymbol.trend(kilograms: 0.004).state == .holding)
        #expect(PaceSymbol.trend(kilograms: -0.004).state == .holding)
        #expect(PaceSymbol.trend(kilograms: .nan).state == .holding)
        #expect(PaceSymbol.trend(kilograms: 0.3).tone == .neutral)
    }

    @Test func everyStateReadsBackFromItsLabel() {
        for state in PaceSymbol.State.allCases {
            #expect(PaceSymbol(word: PaceSymbol(state).label)?.state == state)
        }
    }

    @Test func narrowFacesGetAShortWord() {
        #expect(PaceSymbol(PaceSymbol.State.slower).shortLabel == "Slower")
        #expect(PaceSymbol(PaceSymbol.State.faster).shortLabel == "Faster")
        #expect(PaceSymbol(PaceSymbol.State.onTrack).shortLabel == "In range")
        #expect(PaceSymbol(PaceSymbol.State.offTrack).shortLabel == "Off track")
        #expect(PaceSymbol.shortWord("Slower than planned") == "Slower")
        #expect(PaceSymbol.shortWord("Faster than planned") == "Faster")
        #expect(PaceSymbol.shortWord("Gathering data") == "Gathering")
        // A word a newer build adds stays as it is; none is none.
        #expect(PaceSymbol.shortWord("Something new") == "Something new")
        #expect(PaceSymbol.shortWord(nil) == nil)
        #expect(PaceSymbol.shortWord(" ") == nil)
        // Never longer than the full words.
        for state in PaceSymbol.State.allCases {
            let symbol = PaceSymbol(state)
            #expect(symbol.shortLabel.count <= symbol.label.count)
        }
    }
}
