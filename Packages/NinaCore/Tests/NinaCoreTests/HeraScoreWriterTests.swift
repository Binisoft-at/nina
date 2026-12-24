import Foundation
import Testing
@testable import NinaCore

/// Writing and removing `<group>/Nina/hera/score.json` (HeraScoreWriter): only while Hera's folder
/// exists, only when the scores changed or once a day, removed when switched off or when Hera is gone.
/// Temporary folders laid out like the App Group; made-up scores.
@Suite("Nutrition score file for Hera – writing")
struct HeraScoreWriterTests {
    static let vienna = TimeZone(identifier: "Europe/Vienna") ?? .current
    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    static let today = DayKey(year: 2030, month: 3, day: 14)

    static func time(_ text: String) -> Date { ExchangeDate.parse(text) ?? Date(timeIntervalSince1970: 0) }

    /// Yesterday final at 78, today so far at `todayValue`.
    static func file(today todayValue: Double = 66, writtenAt: String = "2030-03-14T08:00:00+01:00") -> HeraScoreFile {
        let scores: [DayKey: NutritionScore] = [
            today.adding(days: -1, calendar: utc): NutritionScore(state: .final, value: 78.2, coverage: 80),
            today: NutritionScore(state: .soFar, value: todayValue, coverage: 45),
        ]
        return HeraScoreFile.make(scores: scores, today: today, appVersion: "1.9.0", writtenAt: time(writtenAt), timeZone: vienna,
                                  calendar: utc)
    }

    /// A group folder; with `hera`, Hera's folder in it (Hera made it at its first start).
    final class Group {
        let root: URL

        init(hera: Bool = true) {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("nina-hera-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            if hera { addHera() }
        }

        func addHera() {
            try? FileManager.default.createDirectory(at: root.appendingPathComponent("Hera", isDirectory: true),
                                                     withIntermediateDirectories: true)
        }

        var file: URL { HeraScoreWriter.fileURL(groupRoot: root) }
        var data: Data? { try? Data(contentsOf: file) }

        deinit { try? FileManager.default.removeItem(at: root) }
    }

    @Test func theFileSitsInNinasFolder() {
        let group = Group()
        #expect(group.file.path.hasSuffix("/Nina/hera/score.json"))
        #expect(HeraScoreWriter.folder(groupRoot: group.root).path.hasSuffix("/Nina/hera"))
        #expect(HeraScoreFile.notification == "at.binisoft.nina.hera.changed")
    }

    @Test func writtenOnlyWhileHerasFolderExists() throws {
        let group = Group(hera: false)
        #expect(!HeraScoreWriter.isHeraSetUp(groupRoot: group.root))
        #expect(try HeraScoreWriter.sync(Self.file(), groupRoot: group.root) == .nothing)
        #expect(group.data == nil)
        // Nina makes no folder of its own then.
        #expect(!FileManager.default.fileExists(atPath: HeraScoreWriter.folder(groupRoot: group.root).path))

        // A file named "Hera" isn't Hera's folder.
        try Data("x".utf8).write(to: group.root.appendingPathComponent("Hera"))
        #expect(!HeraScoreWriter.isHeraSetUp(groupRoot: group.root))
        try FileManager.default.removeItem(at: group.root.appendingPathComponent("Hera"))

        group.addHera()
        #expect(HeraScoreWriter.isHeraSetUp(groupRoot: group.root))
        #expect(try HeraScoreWriter.sync(Self.file(), groupRoot: group.root) == .written)
        #expect(group.data == Self.file().data)
    }

    @Test func theSameScoresTheSameDayLeaveTheFileAlone() throws {
        let group = Group()
        #expect(try HeraScoreWriter.sync(Self.file(), groupRoot: group.root) == .written)
        let first = try #require(group.data)
        // Later the same day, the same scores: nothing written, `writtenAt` stays.
        #expect(try HeraScoreWriter.sync(Self.file(writtenAt: "2030-03-14T21:30:00+01:00"), groupRoot: group.root) == .unchanged)
        #expect(group.data == first)
        // A changed score: written, with the new time.
        #expect(try HeraScoreWriter.sync(Self.file(today: 70, writtenAt: "2030-03-14T21:40:00+01:00"), groupRoot: group.root)
            == .written)
        let changed = try #require(group.data)
        #expect(String(decoding: changed, as: UTF8.self).contains("\"writtenAt\":\"2030-03-14T21:40:00+01:00\""))
        #expect(String(decoding: changed, as: UTF8.self).contains("\"value\":70"))
        // The next day the same scores are written once more (Hera sees a fresh file every day).
        #expect(try HeraScoreWriter.sync(Self.file(today: 70, writtenAt: "2030-03-15T00:10:00+01:00"), groupRoot: group.root)
            == .written)
        #expect(try HeraScoreWriter.sync(Self.file(today: 70, writtenAt: "2030-03-15T07:00:00+01:00"), groupRoot: group.root)
            == .unchanged)
    }

    @Test func aBrokenOrForeignFileIsReplaced() throws {
        let group = Group()
        try FileManager.default.createDirectory(at: group.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: group.file)
        #expect(try HeraScoreWriter.sync(Self.file(), groupRoot: group.root) == .written)
        #expect(group.data == Self.file().data)
        #expect(HeraScoreWriter.writtenAt(in: Data("{}".utf8)) == nil)
        #expect(HeraScoreWriter.writtenAt(in: Self.file().data) == "2030-03-14T08:00:00+01:00")
    }

    @Test func switchedOffOrHeraGoneTheFileIsRemoved() throws {
        let group = Group()
        try HeraScoreWriter.sync(Self.file(), groupRoot: group.root)
        // Off (no file to write): removed with the empty hera folder; then nothing more to do.
        #expect(try HeraScoreWriter.sync(nil, groupRoot: group.root) == .removed)
        #expect(group.data == nil)
        #expect(!FileManager.default.fileExists(atPath: HeraScoreWriter.folder(groupRoot: group.root).path))
        #expect(try HeraScoreWriter.sync(nil, groupRoot: group.root) == .nothing)
        // Nina's exchange folder next to it stays.
        let exchange = group.root.appendingPathComponent("Nina/exchange", isDirectory: true)
        try FileManager.default.createDirectory(at: exchange, withIntermediateDirectories: true)
        try HeraScoreWriter.sync(Self.file(), groupRoot: group.root)
        // Hera was deleted from the device (its folder went): removed at the next pass.
        try FileManager.default.removeItem(at: group.root.appendingPathComponent("Hera"))
        #expect(try HeraScoreWriter.sync(Self.file(), groupRoot: group.root) == .removed)
        #expect(group.data == nil)
        #expect(FileManager.default.fileExists(atPath: exchange.path))
    }

    @Test func onlyAChangeNotifiesHera() {
        #expect(HeraScoreWriter.Change.written.notifies)
        #expect(HeraScoreWriter.Change.removed.notifies)
        #expect(!HeraScoreWriter.Change.unchanged.notifies)
        #expect(!HeraScoreWriter.Change.nothing.notifies)
    }

    @Test func aFileWithoutScoresIsStillWritten() throws {
        // Switched on, but no day has a score yet (nothing logged): Hera learns Nina is there.
        let group = Group()
        let empty = HeraScoreFile.make(scores: [:], today: Self.today, appVersion: "1.9.0",
                                       writtenAt: Self.time("2030-03-14T08:00:00+01:00"), timeZone: Self.vienna, calendar: Self.utc)
        #expect(try HeraScoreWriter.sync(empty, groupRoot: group.root) == .written)
        #expect(String(decoding: group.data ?? Data(), as: UTF8.self).hasSuffix("\"scores\":[]}\n"))
    }

    // MARK: Settings → Hera

    @Test func theStatusLine() {
        let en = Locale(identifier: "en_US")
        func line(score: Bool = true, on: Bool = true, hera: Bool? = true, written: Date? = nil) -> String {
            HeraScoreWriter.statusLine(scoreShown: score, isOn: on, heraFound: hera, lastWritten: written, locale: en,
                                       timeZone: Self.vienna)
        }
        #expect(line(score: false) == "Off while the nutrition score is hidden")
        #expect(line(on: false) == "Off")
        #expect(line(hera: false) == "Hera isn't on this device")
        #expect(line() == "Nothing written yet")
        #expect(line(hera: nil) == "Nothing written yet")
        let written = line(written: Self.time("2030-03-14T21:15:00+01:00"))
        #expect(written.hasPrefix("Last written "), "\(written)")
        #expect(written.contains("2030") && written.contains("14"), "\(written)")
    }
}
