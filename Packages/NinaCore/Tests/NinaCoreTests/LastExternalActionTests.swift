import Foundation
import Testing
@testable import NinaCore

private let externalNow = Date(timeIntervalSince1970: 1_900_000_000)

private func externalFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("nina-external-\(UUID().uuidString)", isDirectory: true)
}

private func water(at: Date = externalNow) -> LastExternalAction {
    LastExternalAction(kind: .water, source: .widget, what: "250 ml water", day: DayKey("2030-01-08")!, at: at,
                       ids: [UUID(uuidString: "00000000-0000-0000-0000-000000000001")!])
}

@Suite("Last action outside the app")
struct LastExternalActionTests {
    @Test("The toast's message names what, how and where")
    func message() {
        #expect(water().message == "Added from the widget: 250 ml water")
        let eaten = LastExternalAction(kind: .status, source: .notification, what: "Overnight Oats", day: DayKey("2030-01-08")!,
                                       at: externalNow, previous: EntryStatus.planned.rawValue, verb: "Marked as eaten")
        #expect(eaten.message == "Marked as eaten from a notification: Overnight Oats")
        let check = LastExternalAction(kind: .check, source: .control, what: " ", day: DayKey("2030-01-08")!, at: externalNow,
                                       target: "vitd")
        #expect(check.message == "Ticked from Control Center")
        #expect(LastExternalAction(kind: .weight, source: .siri, what: "74.6 kg", day: DayKey("2030-01-08")!, at: externalNow)
            .message == "Logged with Siri: 74.6 kg")
    }

    @Test("Undo is offered for 10 minutes, not for a change from the future")
    func fresh() {
        let action = water()
        #expect(action.isFresh(now: externalNow))
        #expect(action.isFresh(now: externalNow.addingTimeInterval(9 * 60 + 59)))
        #expect(action.isFresh(now: externalNow.addingTimeInterval(LastExternalAction.freshness)))
        #expect(!action.isFresh(now: externalNow.addingTimeInterval(10 * 60 + 1)))
        #expect(!action.isFresh(now: externalNow.addingTimeInterval(-3600)))
    }

    @Test("Recorded, read back and taken once")
    func file() throws {
        let folder = externalFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(LastExternalAction.take(from: folder, now: externalNow) == nil)

        let action = water()
        try action.record(in: folder)
        #expect(LastExternalAction.read(from: folder) == action)
        #expect(LastExternalAction.take(from: folder, now: externalNow.addingTimeInterval(60)) == action)
        // Taken: gone.
        #expect(LastExternalAction.take(from: folder, now: externalNow.addingTimeInterval(60)) == nil)
        #expect(!FileManager.default.fileExists(atPath: LastExternalAction.url(in: folder).path))
    }

    @Test("A newer action replaces the older one")
    func replaces() throws {
        let folder = externalFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try water().record(in: folder)
        let later = LastExternalAction(kind: .logged, source: .widget, what: "Usual breakfast", day: DayKey("2030-01-08")!,
                                       at: externalNow.addingTimeInterval(30), ids: [UUID(), UUID()])
        try later.record(in: folder)
        #expect(LastExternalAction.take(from: folder, now: externalNow.addingTimeInterval(60)) == later)
    }

    @Test("A stale or broken file is removed and offers nothing")
    func stale() throws {
        let folder = externalFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try water().record(in: folder)
        #expect(LastExternalAction.take(from: folder, now: externalNow.addingTimeInterval(3600)) == nil)
        #expect(!FileManager.default.fileExists(atPath: LastExternalAction.url(in: folder).path))

        try Data("{ not json".utf8).write(to: LastExternalAction.url(in: folder))
        #expect(LastExternalAction.take(from: folder, now: externalNow) == nil)
        #expect(!FileManager.default.fileExists(atPath: LastExternalAction.url(in: folder).path))
    }

    @Test("The file is plain JSON with ISO dates and the day as text")
    func json() throws {
        let folder = externalFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try water().record(in: folder)
        let text = try String(contentsOf: LastExternalAction.url(in: folder), encoding: .utf8)
        #expect(text.contains("\"day\":\"2030-01-08\""))
        #expect(text.contains("\"kind\":\"water\""))
        #expect(text.contains("\"source\":\"widget\""))
        #expect(water().dayKey == DayKey("2030-01-08"))
    }

    @Test("Every kind has a symbol and a verb")
    func kinds() {
        for kind in LastExternalAction.Kind.allCases {
            let action = LastExternalAction(kind: kind, source: .widget, what: "x", day: DayKey("2030-01-08")!, at: externalNow)
            #expect(!action.symbol.isEmpty)
            #expect(action.message.hasSuffix("from the widget: x"))
        }
    }
}
