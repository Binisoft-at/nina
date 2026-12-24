import Foundation
import Testing
@testable import NinaCore

// `nina://score` (the nutrition score of a day) and the two synced switches: "Show nutrition score"
// and "Deliver to Hera". Kept apart from NinaLinkTests and SyncedSettingsTests.

@Suite("Nutrition score link and settings")
struct NutritionScoreLinkTests {
    @Test func theScoreLinkRoundTrips() {
        let day = DayKey(year: 2030, month: 3, day: 14)
        #expect(NinaLink.score(day: nil).string == "nina://score")
        #expect(NinaLink.score(day: day).string == "nina://score?day=2030-03-14")
        for link in [NinaLink.score(day: nil), .score(day: day)] {
            #expect(NinaLink.parse(link.string) == link)
            #expect(NinaLink.parse(link.url) == link)
        }
        #expect(NinaLink.parse("nina://score?day=garbage") == .score(day: nil))
        #expect(NinaLink.parse("nina://score/") == .score(day: nil))
        // The watch has no score page: Today.
        #expect(WatchLinkAction.action(for: .score(day: day)) == .today)
    }

    @Test func bothSwitchesAreOnByDefault() {
        let settings = SyncedSettings()
        #expect(settings.nutritionScore)
        #expect(settings.heraDeliver)
        #expect(settings.deliversScoreToHera)
    }

    @Test func theSwitchesSyncAndKeepTheRest() {
        var settings = SyncedSettings()
        settings.nutritionScore = false
        let decoded = SyncedSettings.decoded(settings.encoded)
        #expect(decoded.nutritionScore == false)
        #expect(decoded.heraDeliver)
        #expect(decoded.deliversScoreToHera == false)
        var hera = SyncedSettings()
        hera.heraDeliver = false
        #expect(SyncedSettings.decoded(hera.encoded).heraDeliver == false)
        #expect(SyncedSettings.decoded(hera.encoded).nutritionScore)
        #expect(SyncedSettings.decoded(hera.encoded).deliversScoreToHera == false)
    }

    @Test func aNewerNinasKeysStayWhenTheSwitchesChange() {
        // Text from a newer Nina with a key this one doesn't know: switching the score off keeps it.
        var settings = SyncedSettings(encoded: #"{"futureSwitch":true,"thaliaDeliver":false,"v":9}"#)
        settings.nutritionScore = false
        let text = settings.encoded
        #expect(text.contains(#""futureSwitch":true"#))
        #expect(text.contains(#""nutritionScore":false"#))
        #expect(text.contains(#""v":9"#))
        let back = SyncedSettings(encoded: text)
        #expect(back.thaliaDeliver == false)
        #expect(back.nutritionScore == false)
        #expect(back.heraDeliver)
        #expect(back.has(.nutritionScore))
        #expect(!back.has(.heraDeliver))
        // A broken value reads as the default (on).
        #expect(SyncedSettings(encoded: #"{"nutritionScore":"maybe","heraDeliver":0}"#).nutritionScore)
        #expect(SyncedSettings(encoded: #"{"nutritionScore":"maybe","heraDeliver":0}"#).heraDeliver == false)
    }
}
