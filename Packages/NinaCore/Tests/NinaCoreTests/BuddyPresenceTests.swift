import Foundation
import Testing
@testable import NinaCore

/// How present Nina, the buddy, is on screen (Settings → Nina on screen): full, compact or quiet,
/// synced to every device in `SyncedSettings` (no CloudKit schema change).
@Suite("Buddy presence")
struct BuddyPresenceTests {
    @Test func threeChoicesCompactFirst() {
        #expect(BuddyPresence.allCases == [.full, .compact, .quiet])
        #expect(BuddyPresence.standard == .compact)
        #expect(BuddyPresence.allCases.map(\.title) == ["Full", "Compact", "Quiet"])
        for presence in BuddyPresence.allCases {
            // One sentence each, in plain words.
            #expect(!presence.detail.isEmpty)
            #expect(presence.detail.hasSuffix("."), "\(presence)")
            #expect(presence.detail.filter { $0 == "." }.count == 1, "\(presence)")
        }
        #expect(Set(BuddyPresence.allCases.map(\.detail)).count == 3)
        // Quiet still points to Ask Nina.
        #expect(BuddyPresence.quiet.detail.contains("Ask Nina"))
    }

    @Test func quietTakesTheFigureAndTheUnaskedHints() {
        #expect(BuddyPresence.full.showsFigure)
        #expect(BuddyPresence.compact.showsFigure)
        #expect(!BuddyPresence.quiet.showsFigure)
        #expect(BuddyPresence.full.showsProactiveHints)
        #expect(BuddyPresence.compact.showsProactiveHints)
        #expect(!BuddyPresence.quiet.showsProactiveHints)
    }

    @Test func cardFigureSizes() throws {
        // Unison: 80–120 pt in full, 48–64 in compact, none when quiet.
        let full = try #require(BuddyPresence.full.cardFigure(largeText: false))
        #expect((80...120).contains(full))
        let compact = try #require(BuddyPresence.compact.cardFigure(largeText: false))
        #expect((48...64).contains(compact))
        #expect(compact < full)
        #expect(BuddyPresence.quiet.cardFigure(largeText: false) == nil)
        // The accessibility text sizes: 48 or none, so the text keeps the room.
        #expect(BuddyPresence.full.cardFigure(largeText: true) == 48)
        #expect(BuddyPresence.compact.cardFigure(largeText: true) == nil)
        #expect(BuddyPresence.quiet.cardFigure(largeText: true) == nil)
    }

    @Test func lenientText() {
        #expect(BuddyPresence(text: "quiet") == .quiet)
        #expect(BuddyPresence(text: " Full ") == .full)
        #expect(BuddyPresence(text: "COMPACT\n") == .compact)
        for text: String? in [nil, "", "  ", "loud", "minimal", "full,quiet"] {
            #expect(BuddyPresence(text: text) == nil, "\(String(describing: text))")
        }
    }

    @Test func codableAsItsName() throws {
        let data = try JSONEncoder().encode([BuddyPresence.quiet])
        #expect(String(decoding: data, as: UTF8.self) == #"["quiet"]"#)
        #expect(try JSONDecoder().decode([BuddyPresence].self, from: Data(#"["full","compact"]"#.utf8)) == [.full, .compact])
    }

    // MARK: In the synced settings

    @Test func textWithoutTheSettingIsCompact() {
        // Written before the setting existed, or never set: compact on every device.
        for text in ["", #"{"thaliaDeliver":false,"v":1}"#, #"{"aiEnabled":true,"aiEveningSummary":false,"thaliaDeliver":true}"#,
                     "{oops"] {
            let settings = SyncedSettings(encoded: text)
            #expect(settings.buddyPresence == .compact, "\(text)")
            #expect(!settings.has(.buddyPresence), "\(text)")
        }
        #expect(SyncedSettings().buddyPresence == .compact)
    }

    @Test func roundTrip() throws {
        var settings = SyncedSettings()
        settings.buddyPresence = .quiet
        #expect(settings.encoded == #"{"buddyPresence":"quiet","v":1}"#)
        let read = SyncedSettings(encoded: settings.encoded)
        #expect(read.buddyPresence == .quiet)
        #expect(read.has(.buddyPresence))
        #expect(read.text(.buddyPresence) == "quiet")
        // The other settings keep their defaults.
        #expect(read.thaliaDeliver)
        #expect(read.aiEnabled)
        // Compact picked on purpose is stored, so it wins on every device.
        var back = read
        back.buddyPresence = .compact
        #expect(back.encoded == #"{"buddyPresence":"compact","v":1}"#)
        #expect(SyncedSettings(encoded: back.encoded).has(.buddyPresence))
        #expect(!back.sameValues(as: read))
        // Removed: the default again.
        back.setText(.buddyPresence, nil)
        #expect(!back.has(.buddyPresence))
        #expect(back.buddyPresence == .compact)
        #expect(back.encoded == #"{"v":1}"#)
    }

    @Test func otherSettingsKeepThePresence() throws {
        var settings = SyncedSettings(encoded: #"{"buddyPresence":"full","thaliaDeliver":true,"v":1}"#)
        #expect(settings.buddyPresence == .full)
        // An older Nina that knows only the switches keeps the key when it writes one of them.
        settings.thaliaDeliver = false
        settings.aiEveningSummary = true
        let read = SyncedSettings(encoded: settings.encoded)
        #expect(read.buddyPresence == .full)
        #expect(!read.thaliaDeliver)
        #expect(read.aiEveningSummary)
    }

    @Test func leniencyAndUnknownValues() throws {
        #expect(SyncedSettings(encoded: #"{"buddyPresence":" Quiet "}"#).buddyPresence == .quiet)
        // Not text, or a value only a newer Nina knows: compact here...
        for text in [#"{"buddyPresence":true}"#, #"{"buddyPresence":2}"#, #"{"buddyPresence":null}"#,
                     #"{"buddyPresence":""}"#, #"{"buddyPresence":["quiet"]}"#, #"{"buddyPresence":"whisper"}"#] {
            let settings = SyncedSettings(encoded: text)
            #expect(settings.buddyPresence == .compact, "\(text)")
            #expect(!settings.has(.buddyPresence), "\(text)")
        }
        // ...and the newer value stays stored when this device writes another setting.
        var newer = SyncedSettings(encoded: #"{"buddyPresence":"whisper","v":2}"#)
        newer.thaliaDeliver = false
        let object = try JSONDecoder().decode([String: SyncedSettingsValue].self, from: Data(newer.encoded.utf8))
        #expect(object["buddyPresence"] == .string("whisper"))
        #expect(object["v"] == .number(2))
        // A yes/no word is no presence.
        #expect(!SyncedSettings(encoded: #"{"buddyPresence":"on"}"#).has(.buddyPresence))
    }

    @Test func textReading() {
        let settings = SyncedSettings(encoded: #"{"aiEnabled":false,"buddyPresence":"  full \n"}"#)
        #expect(settings.text(.buddyPresence) == "full")
        // A Bool is no text.
        #expect(settings.text(.aiEnabled) == nil)
        #expect(SyncedSettings(encoded: #"{"buddyPresence":"   "}"#).text(.buddyPresence) == nil)
    }
}
