import Foundation
import Testing
@testable import NinaCore

/// Round 10: `nina://call` – it round-trips, the watch opens Today for it, and the link alone never
/// starts the microphone, whatever it carries.
@Suite("Check-in link")
struct CallLinkTests {
    @Test func roundTrip() throws {
        for link in [NinaLink.call(reason: nil), .call(reason: "evening"), .call(reason: "a reason with spaces & signs")] {
            let parsed = try #require(NinaLink.parse(link.url))
            #expect(parsed == link)
            #expect(NinaLink.parse(link.string) == link)
        }
        #expect(NinaLink.call(reason: nil).string == "nina://call")
        #expect(NinaLink.call(reason: "evening").string == "nina://call?reason=evening")
        #expect(NinaLink.call(reason: nil).host == "call")
        #expect(NinaLink.parse("nina://call?reason=") == .call(reason: nil))
        // The coach's weekly check-in keeps its own link.
        #expect(NinaLink.parse("nina://checkin") == .checkIn)
    }

    @Test func theLinkAloneNeverStartsListening() throws {
        // Nothing a link can carry asks to start: an unknown "start" parameter is dropped.
        let parsed = try #require(NinaLink.parse("nina://call?start=1&listen=true&reason=evening"))
        #expect(parsed == .call(reason: "evening"))
        // The check-in a link opens waits for Start.
        var flow = CallFlow(origin: .link, language: .english)
        let line = CallLine(.opening, "Hi, it's Nina.", language: .english)
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        #expect(flow.handle(.appeared(opening: line, stillNeeded: true, problem: nil), now: now).isEmpty)
        #expect(!flow.isListening)
        #expect(flow.waitsForStart)
        // Every event but Start leaves the microphone off.
        for event: CallFlow.Event in [.finishedSpeaking, .tapped, .heard("yes", isFinal: true), .doneTapped, .tick, .ninaSlow,
                                      .addTapped, .retryTapped, .voiceFailed] {
            let effects = flow.handle(event, now: now.addingTimeInterval(60))
            #expect(!effects.contains { if case .listen = $0 { true } else { false } }, "\(event)")
            #expect(!flow.isListening)
        }
    }

    @Test func theWatchOpensToday() {
        #expect(WatchLinkAction.action(for: .call(reason: "evening")) == .today)
        #expect(WatchLinkAction.action(for: .call(reason: nil)) == .today)
    }

    @Test func theRingCarriesTheLink() {
        #expect(CallPlan.Reason.evening.rawValue == "evening")
        #expect(NinaLink.parse(NinaLink.call(reason: CallPlan.Reason.evening.rawValue).url) == .call(reason: "evening"))
    }

    @Test func speechLocalesFollowTheFoodLanguage() {
        #expect(CallLanguage(.german) == .german)
        #expect(CallLanguage(.english) == .english)
        #expect(CallLanguage.german.recognitionLocales(device: "de_AT") == ["de-AT", "de-DE", "de-CH"])
        #expect(CallLanguage.german.recognitionLocales(device: "de-LU") == ["de-LU", "de-AT", "de-DE", "de-CH"])
        #expect(CallLanguage.german.recognitionLocales(device: "en-US") == ["de-AT", "de-DE", "de-CH"])
        #expect(CallLanguage.english.recognitionLocales(device: "en_US").first == "en-US")
        #expect(CallLanguage.english.systemVoiceLanguages.first == "en-GB")
        #expect(CallDevice.allCases.filter(\.canTalk) == [.phone, .pad])
    }
}
