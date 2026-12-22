import Foundation
import Testing
@testable import NinaCore

@Suite("Recent undo")
struct RecentUndoTests {
    private let now = Date(timeIntervalSince1970: 1_900_000_000)

    @Test("Offered for two minutes")
    func lifetime() {
        let undo = RecentUndo(message: "Deleted Banana", createdAt: now)
        #expect(undo.isAvailable(now: now))
        #expect(undo.isAvailable(now: now.addingTimeInterval(119)))
        #expect(!undo.isAvailable(now: now.addingTimeInterval(120)))
        #expect(!undo.isAvailable(now: now.addingTimeInterval(-600)))
        #expect(undo.expiresAt == now.addingTimeInterval(120))
    }

    @Test("The menu title quotes the message, shortened at a word")
    func title() {
        #expect(RecentUndo(message: "Deleted Banana", createdAt: now).menuTitle == "Undo “Deleted Banana”")
        let long = RecentUndo(message: "Copied 12 entries from yesterday to today's breakfast", createdAt: now)
        #expect(long.menuTitle == "Undo “Copied 12 entries from yesterday to…”")
        #expect(RecentUndo.shortened(String(repeating: "x", count: 50)) == String(repeating: "x", count: 35) + "…")
        #expect(long.accessibilityName == "Undo Copied 12 entries from yesterday to today's breakfast")
    }

    @Test("The undo runs once, whichever way it's reached")
    func once() {
        var count = 0
        let box = RunOnce { count += 1 }
        #expect(!box.hasRun)
        #expect(box.run())
        #expect(!box.run())
        #expect(!box.run())
        #expect(count == 1)
        #expect(box.hasRun)
    }
}
