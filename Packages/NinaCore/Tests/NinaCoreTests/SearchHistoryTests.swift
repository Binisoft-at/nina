import Foundation
import Testing
@testable import NinaCore

// The Search tab's recent searches and the log sheet's day choices. Made-up searches.

@Suite("Recent searches and log day choices")
struct SearchHistoryTests {
    @Test func newestFirstEachOnce() {
        var list: [String] = []
        list = SearchHistory.adding("sushi", to: list)
        list = SearchHistory.adding("  Oat   porridge ", to: list)
        list = SearchHistory.adding("SUSHI", to: list)
        #expect(list == ["SUSHI", "Oat porridge"])
    }

    @Test func keepsAtMostEight() {
        var list: [String] = []
        for index in 1...12 {
            list = SearchHistory.adding("food \(index)", to: list)
        }
        #expect(list.count == SearchHistory.limit)
        #expect(list.first == "food 12")
        #expect(list.last == "food 5")
    }

    @Test func blankHashAndPastesAreNotKept() {
        let list = ["egg"]
        #expect(SearchHistory.adding("   ", to: list) == list)
        #expect(SearchHistory.adding("#", to: list) == list)
        #expect(SearchHistory.adding(String(repeating: "a", count: 61), to: list) == list)
        #expect(SearchHistory.adding("#gym", to: list) == ["#gym", "egg"])
    }

    @Test func removingAndStoring() {
        let list = ["egg", "Banana", "rice"]
        #expect(SearchHistory.removing("banana", from: list) == ["egg", "rice"])
        let stored = SearchHistory.encode(list)
        #expect(stored == "egg\nBanana\nrice")
        #expect(SearchHistory.decode(stored) == list)
        #expect(SearchHistory.decode("") == [])
        #expect(SearchHistory.decode("\n\n a \n") == ["a"])
    }

    @Test func dayChoices() {
        let calendar = Calendar(identifier: .gregorian)
        let today = DayKey("2030-03-10")!
        #expect(LogDayChoice.yesterday.day(today: today, calendar: calendar) == DayKey("2030-03-09"))
        #expect(LogDayChoice.today.day(today: today, calendar: calendar) == today)
        #expect(LogDayChoice.tomorrow.day(today: today, calendar: calendar) == DayKey("2030-03-11"))
        #expect(LogDayChoice.other.day(today: today, calendar: calendar) == nil)
        #expect(LogDayChoice.selected(today, today: today, calendar: calendar) == .today)
        #expect(LogDayChoice.selected(DayKey("2030-03-11")!, today: today, calendar: calendar) == .tomorrow)
        #expect(LogDayChoice.selected(DayKey("2030-03-09")!, today: today, calendar: calendar) == .yesterday)
        #expect(LogDayChoice.selected(DayKey("2030-03-01")!, today: today, calendar: calendar) == .other)
        #expect(LogDayChoice.other.title == "Other Day\u{2026}")
    }
}
