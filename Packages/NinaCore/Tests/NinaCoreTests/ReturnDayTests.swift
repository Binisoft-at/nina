import Foundation
import Testing
@testable import NinaCore

/// Round 9: after 10 minutes away, or on a new diary day, Today shows today again; a link that
/// picked a day after Nina went to the background wins.
@Suite("Return day")
struct ReturnDayTests {
    let today = DayKey(year: 2026, month: 12, day: 23)
    var yesterday: DayKey { today.adding(days: -1, calendar: AITestData.calendar) }
    let left = Date(timeIntervalSince1970: 1_798_000_000)

    func back(after seconds: TimeInterval, selected: DayKey? = nil, previousToday: DayKey? = nil, chosenAt: Date? = nil,
              resetAfter: TimeInterval = ReturnDay.resetAfter) -> DayKey {
        ReturnDay.day(selected: selected ?? yesterday, previousToday: previousToday ?? today, today: today,
                      backgroundedAt: left, chosenAt: chosenAt, now: left.addingTimeInterval(seconds), resetAfter: resetAfter)
    }

    @Test func tenMinutesAwayGoesBackToToday() {
        #expect(ReturnDay.resetAfter == 600)
        #expect(back(after: 9 * 60) == yesterday)
        #expect(back(after: 599) == yesterday)
        #expect(back(after: 600) == today)
        #expect(back(after: 3 * 3600) == today)
    }

    @Test func aNewDiaryDayGoesToToday() {
        #expect(back(after: 60, previousToday: yesterday) == today)
        // Even when the day on screen was the old today.
        #expect(back(after: 60, selected: yesterday, previousToday: yesterday) == today)
    }

    @Test func aDayAheadResetsToo() {
        let ahead = today.adding(days: 2, calendar: AITestData.calendar)
        #expect(back(after: 120, selected: ahead) == ahead)
        #expect(back(after: 601, selected: ahead) == today)
    }

    /// Never left (Control Center, a notification banner pulled down): nothing changes.
    @Test func neverLeftKeepsTheDay() {
        let day = ReturnDay.day(selected: yesterday, previousToday: yesterday, today: today, backgroundedAt: nil,
                                chosenAt: nil, now: left.addingTimeInterval(86_400))
        #expect(day == yesterday)
    }

    @Test func aLinkThatPickedADayAfterLeavingWins() {
        #expect(back(after: 3600, chosenAt: left.addingTimeInterval(3599)) == yesterday)
        #expect(back(after: 3600, previousToday: yesterday, chosenAt: left.addingTimeInterval(10)) == yesterday)
        // Picked before leaving: the usual rules.
        #expect(back(after: 3600, chosenAt: left.addingTimeInterval(-10)) == today)
        #expect(back(after: 3600, chosenAt: left) == today)
    }

    /// Open question 3 B: never reset by time, only on a new day.
    @Test func neverByTime() {
        #expect(back(after: 86_000, resetAfter: .infinity) == yesterday)
        #expect(back(after: 60, previousToday: yesterday, resetAfter: .infinity) == today)
    }
}
