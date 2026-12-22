import Foundation
import Testing
@testable import NinaCore

@Suite("nina:// links on the watch")
struct WatchLinkActionTests {
    func action(_ text: String) -> WatchLinkAction {
        WatchLinkAction.action(for: NinaLink.parse(text))
    }

    @Test func pagesAndLogging() {
        #expect(action("nina://today") == .today)
        #expect(action("nina://add?meal=lunch") == .log(meal: "lunch"))
        #expect(action("nina://add") == .log(meal: nil))
        #expect(action("nina://add?meal=dinner&text=2%20eggs%20and%20a%20toast") == .confirm(text: "2 eggs and a toast", meal: "dinner"))
        #expect(action("nina://add?text=%20%20") == .log(meal: nil))
        #expect(action("nina://log?item=usda%3A09040&meal=breakfast") == .logItem(item: "usda:09040", meal: "breakfast"))
        #expect(action("nina://quick") == .log(meal: nil))
        // No camera on the watch: the Log page.
        #expect(action("nina://scan") == .log(meal: nil))
        #expect(action("nina://log?item=usda%3A09040").page == "log")
    }

    @Test func water() {
        #expect(action("nina://water") == .water(milliliters: nil))
        #expect(action("nina://water?ml=330") == .water(milliliters: 330))
        // Not an amount of water: nothing is added.
        #expect(action("nina://water?ml=-250") == .today)
        #expect(action("nina://water?ml=abc") == .today)
        #expect(WatchLinkAction.water(milliliters: nil).page == "today")
    }

    @Test func coach() {
        #expect(action("nina://weigh") == .weighIn)
        #expect(action("nina://weigh?value=74.2") == .weighIn)
        #expect(action("nina://check/creatine") == .check(id: "creatine", state: .done))
        #expect(action("nina://check/creatine?state=open") == .check(id: "creatine", state: nil))
        #expect(action("nina://check/creatine?state=skipped") == .check(id: "creatine", state: .skipped))
        #expect(action("nina://check") == .today)
        #expect(action("nina://daytype/gym") == .dayType(id: "gym"))
        #expect(action("nina://daytype") == .dayType(id: nil))
        #expect(action("nina://measure?mode=weekly") == .coach)
        #expect(action("nina://checkin") == .coach)
        #expect(WatchLinkAction.weighIn.page == "coach")
        #expect(WatchLinkAction.check(id: "x", state: nil).page == "coach")
    }

    @Test func whatOnlyTheIPhoneHasOpensToday() {
        #expect(action("nina://import") == .today)
        #expect(action("nina://settings") == .today)
        #expect(action("nina://foods") == .today)
        #expect(action("nina://nonsense") == .today)
        #expect(WatchLinkAction.action(for: nil) == .today)
        #expect(action("https://example.com/today") == .today)
    }
}
