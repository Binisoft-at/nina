import Foundation
import Testing
@testable import NinaCore

@Suite("Watch demo screens")
struct WatchDemoScreenTests {
    @Test func namesAndVariants() throws {
        let today = try #require(WatchDemoScreen.parse("today"))
        #expect(today == WatchDemoScreen(name: .today))
        #expect(today.page == "today")
        #expect(!today.pushesScreen)

        let dimmed = try #require(WatchDemoScreen.parse("today:aod"))
        #expect(dimmed.isDimmed && !dimmed.largeText)
        let both = try #require(WatchDemoScreen.parse("Coach:AX:aod"))
        #expect(both.name == .coach && both.isDimmed && both.largeText)
        #expect(WatchDemoScreen.parse("log:ax")?.largeText == true)
        #expect(WatchDemoScreen.parse("today:workout")?.showsWorkout == true)
        // Unknown variants are ignored, unknown names aren't screens.
        #expect(WatchDemoScreen.parse("today:sparkles") == WatchDemoScreen(name: .today))
        #expect(WatchDemoScreen.parse("settings") == nil)
        #expect(WatchDemoScreen.parse("") == nil)
        #expect(WatchDemoScreen.parse(nil) == nil)
    }

    @Test func innerScreensOpenOnTheirPage() {
        let pages = WatchDemoScreen.Name.allCases.map { WatchDemoScreen(name: $0).page }
        #expect(pages == ["today", "log", "coach", "log", "log", "log", "coach", "today", "coach"])
        #expect(WatchDemoScreen(name: .amount).pushesScreen)
        #expect(WatchDemoScreen.parse("quick:ax") == WatchDemoScreen(name: .quick, largeText: true))
        #expect(WatchDemoScreen(name: .quick).pushesScreen)
        #expect(WatchDemoScreen(name: .weighin).pushesScreen)
        #expect(!WatchDemoScreen(name: .log).pushesScreen)
    }

    @Test func upNextIsWorkedOutAtAFixedTime() {
        #expect(WatchDemoScreen(name: .today).nextUpMinutes == 18 * 60 + 15)
        #expect(WatchDemoScreen(name: .today, showsWorkout: true).nextUpMinutes == 14 * 60 + 30)
    }
}
