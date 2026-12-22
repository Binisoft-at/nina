import Foundation
import Testing
@testable import NinaCore

@Suite("Watch returns to Today after a break")
struct WatchReturnTests {
    let left = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func eightMinutesAwayGoesBackToToday() {
        let justUnder = left.addingTimeInterval(7 * 60 + 59)
        let justOver = left.addingTimeInterval(8 * 60 + 1)
        #expect(!WatchReturn.resetsToToday(inactiveSince: left, now: justUnder))
        #expect(WatchReturn.resetsToToday(inactiveSince: left, now: justOver))
        #expect(WatchReturn.resetsToToday(inactiveSince: left, now: left.addingTimeInterval(WatchReturn.threshold)))
    }

    @Test func neverLeftOrAScreenOpenStays() {
        #expect(!WatchReturn.resetsToToday(inactiveSince: nil, now: left.addingTimeInterval(3_600)))
        // In the middle of a weigh-in: the person comes back to it.
        #expect(!WatchReturn.resetsToToday(inactiveSince: left, now: left.addingTimeInterval(3_600), screenIsOpen: true))
    }

    @Test func aClockSetBackCountsAsNoTime() {
        #expect(!WatchReturn.resetsToToday(inactiveSince: left, now: left.addingTimeInterval(-3_600)))
    }
}
