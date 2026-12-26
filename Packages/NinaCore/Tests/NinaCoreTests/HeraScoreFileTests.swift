import Foundation
import Testing
@testable import NinaCore

// Nina's nutrition scores for Hera (`<group>/Nina/hera/score.json`): the agreed keys in a fixed
// order, byte for byte (Fixtures/hera-score.json, made-up numbers – the same file goes to Hera's
// session for its reader test), the last 62 days, one entry per day, the tip only on the newest
// day, names ≤ 24 and tips ≤ 90 characters, times with their offset and at most 128 KB.

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar
}

private let heraToday = DayKey(year: 2030, month: 3, day: 14)
/// 2030-03-14 08:00 in Vienna (UTC+1).
private let heraWritten = Date(timeIntervalSince1970: 1_899_702_000)
private let vienna = TimeZone(identifier: "Europe/Vienna") ?? .current

/// Two made-up days: yesterday final, today so far.
private func fixtureScores() -> [DayKey: NutritionScore] {
    let yesterday = heraToday.adding(days: -1, calendar: utc)
    let pattern = FoodPattern(loggedDays: 7, tellingShare: 0.85, vegetableGrams: 180, fruitGrams: 160, wholeGrainGrams: 45,
                              nutLegumeServings: 0.5, redMeatServings: 0.3, differentPlants: 22, differentFoods: 17,
                              dayGroups: [.grains, .dairy, .meatFish, .vegetables], usualGroups: 4.4)
    let final = NutritionScoreEngine.score(scoreDay(energy: 2_150, protein: 128, fibre: 24, sugar: 70, saturated: 22, mono: 30, poly: 14,
                                                    sodium: 2_600, alcohol: 10, meals: .init(reached: 3, count: 4), pattern: pattern,
                                                    micros: 0.8))
    let running = NutritionScoreEngine.score(scoreDay(.running, energy: 900, protein: 52, fibre: 9, sugar: 30, saturated: 10, mono: 12,
                                                      poly: 6, sodium: 1_300, meals: .init(reached: 1, count: 4), pattern: pattern,
                                                      micros: 0.3))
    return [yesterday: final, heraToday: running]
}

@Suite("Nutrition score file for Hera")
struct HeraScoreFileTests {
    static func fixtureFile() -> HeraScoreFile {
        HeraScoreFile.make(scores: fixtureScores(), today: heraToday, appVersion: "1.9.0", writtenAt: heraWritten, timeZone: vienna,
                           calendar: utc)
    }

    @Test func theFileIsByteForByteTheFixture() throws {
        guard let url = Bundle.module.url(forResource: "hera-score", withExtension: "json", subdirectory: "Fixtures") else {
            Issue.record("Fixtures/hera-score.json is missing")
            return
        }
        let fixture = try Data(contentsOf: url)
        let written = Self.fixtureFile().data
        #expect(written == fixture, "\n\(String(decoding: written, as: UTF8.self))")
    }

    @Test func itIsValidJSONWithTheAgreedKeys() throws {
        let data = Self.fixtureFile().data
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(object?["v"] as? Int == 1)
        #expect(object?["source"] as? String == "nina")
        #expect(object?["appVersion"] as? String == "1.9.0")
        #expect(object?["writtenAt"] as? String == "2030-03-14T08:00:00+01:00")
        #expect(object?["scoreVersion"] as? Int == NutritionScoreEngine.version)
        let scores = object?["scores"] as? [[String: Any]] ?? []
        #expect(scores.count == 2)
        #expect(scores.map { $0["day"] as? String } == ["2030-03-13", "2030-03-14"])
        #expect(scores.allSatisfy { $0["kind"] as? String == "nutrition" })
        #expect(scores[0]["isRunning"] == nil)
        #expect(scores[1]["isRunning"] as? Bool == true)
        #expect(scores[0]["tip"] == nil)
        let tip = scores[1]["tip"] as? [String: String]
        #expect(tip?["url"] == "nina://score?day=2030-03-14")
        #expect(scores[1]["confidence"] as? String == "low")
        for score in scores {
            let value = score["value"] as? Int ?? -1
            #expect((0...100).contains(value))
            let parts = score["parts"] as? [[String: Any]] ?? []
            #expect(!parts.isEmpty)
            let weights = parts.compactMap { $0["weight"] as? Int }.reduce(0, +)
            #expect(weights == 100, "weights add up to 100: \(weights)")
            for part in parts {
                #expect(NutritionScore.PartID(rawValue: part["id"] as? String ?? "") != nil)
                #expect((part["en"] as? String ?? "").count <= 24)
                #expect((part["de"] as? String ?? "").count <= 24)
            }
        }
        // The keys in the agreed order, on every line.
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.hasPrefix("{\"v\":1,\"source\":\"nina\",\"appVersion\":\"1.9.0\",\"writtenAt\":"))
        #expect(text.contains("{\"kind\":\"nutrition\",\"day\":\"2030-03-13\",\"value\":"))
        #expect(text.hasSuffix("\n]}\n"))
    }

    @Test func theSameScoresGiveTheSameBytes() {
        #expect(Self.fixtureFile().data == Self.fixtureFile().data)
        // Order of the input doesn't matter.
        let scores = fixtureScores()
        let entries = scores.keys.sorted().compactMap { HeraScoreFile.entry(day: $0, scores[$0]!) }
        let forward = HeraScoreFile(appVersion: "1", writtenAt: heraWritten, timeZone: vienna, scores: entries)
        let backward = HeraScoreFile(appVersion: "1", writtenAt: heraWritten, timeZone: vienna, scores: entries.reversed())
        #expect(forward.text == backward.text)
    }

    @Test func onlyDaysWithAScoreAndTheLast62() {
        var scores: [DayKey: NutritionScore] = [:]
        for offset in 0..<100 {
            scores[heraToday.adding(days: -offset, calendar: utc)] = NutritionScore(state: .final, value: Double(50 + offset % 40),
                                                                                    coverage: 90)
        }
        scores[heraToday] = NutritionScore(state: .notYet)
        scores[heraToday.adding(days: -1, calendar: utc)] = NutritionScore(state: .notScored(.tooLittleLogged))
        scores[heraToday.adding(days: 1, calendar: utc)] = NutritionScore(state: .final, value: 80, coverage: 90)
        let file = HeraScoreFile.make(scores: scores, today: heraToday, appVersion: "1", writtenAt: heraWritten, calendar: utc)
        #expect(file.scores.count == 60)
        #expect(file.scores.first?.day == heraToday.adding(days: -61, calendar: utc))
        #expect(file.scores.last?.day == heraToday.adding(days: -2, calendar: utc))
        #expect(file.scores.allSatisfy { !$0.isRunning })
        #expect(file.scores.filter { $0.tip != nil }.count <= 1)
    }

    @Test func oneEntryPerDayAndTheTipOnlyOnTheNewest() {
        let tip = HeraScoreFile.Tip(en: "A tip", de: "Ein Tipp", url: "nina://score")
        let day = heraToday.adding(days: -1, calendar: utc)
        let file = HeraScoreFile(appVersion: "1", writtenAt: heraWritten, scores: [
            HeraScoreFile.Score(day: day, value: 60, confidence: .high, tip: tip),
            HeraScoreFile.Score(day: day, value: 70, confidence: .high, tip: tip),
            HeraScoreFile.Score(day: heraToday, value: 80, confidence: .low, isRunning: true, tip: tip),
            HeraScoreFile.Score(day: heraToday.adding(days: -5, calendar: utc), value: 140, confidence: .medium),
        ])
        #expect(file.scores.map(\.value) == [100, 70, 80])
        #expect(file.scores.map { $0.tip != nil } == [false, false, true])
    }

    @Test func namesAndTipsAreCutToTheirLimits() {
        let long = String(repeating: "word ", count: 30)
        let tip = HeraScoreFile.Tip(en: long, de: long, url: "nina://score")
        #expect(tip.en.count <= 90)
        #expect(tip.en.hasSuffix("…"))
        let part = HeraScoreFile.Part(id: "fibre", value: 50, weight: 12, en: "A very long name of a part here", de: "Kurz")
        #expect(part.en.count <= 24)
        #expect(part.de == "Kurz")
        for id in NutritionScore.PartID.allCases {
            #expect(NutritionScoreCopy.title(id).count <= 24, "\(id)")
            #expect(NutritionScoreCopy.title(id, .german).count <= 24, "\(id)")
        }
        // Every tip Nina can send fits without being cut.
        for (key, tips) in NutritionScoreCopy.roomTips {
            #expect(tips.en.count <= 90, "\(key)")
            #expect(tips.de.count <= 90, "\(key)")
        }
    }

    @Test func theTodayTipNamesTheProteinToGo() {
        let score = NutritionScoreEngine.score(scoreDay(.running, energy: 900, protein: 52))
        let tip = NutritionScoreCopy.heraTip(score, day: heraToday)
        #expect(tip?.en == "98 g protein to go today – eggs, yogurt, fish or tofu fit well.")
        #expect(tip?.de == "Heute noch 98 g Eiweiß – Eier, Topfen, Fisch oder Tofu passen gut.")
        #expect(tip?.url == "nina://score?day=2030-03-14")
        // A finished day: the part with the most room.
        let past = NutritionScoreEngine.score(scoreDay(fibre: 15.5))
        #expect(NutritionScoreCopy.heraTip(past, day: heraToday)?.en == NutritionScoreCopy.room("fibre"))
        // Nothing with room: no tip.
        #expect(NutritionScoreCopy.heraTip(NutritionScoreEngine.score(scoreDay(isTraining: true)), day: heraToday) == nil)
    }

    @Test func theTipIsNeverAboutADayAboveOrBelowTheRange() {
        // 2,900 kcal on 2,000 is 45 % off: calories leave all their points, the most room – but a day
        // above the range has no next step, so Hera gets the fiber tip.
        let over = NutritionScoreEngine.score(scoreDay(energy: 2_900, fibre: 25))
        #expect(over.mostRoom?.id == .energy)
        let fibre = over.part(.fibre)
        #expect((fibre?.quality ?? 100) < 85)
        #expect(NutritionScoreCopy.heraTip(over, day: heraToday)?.en == NutritionScoreCopy.room("fibre"))
        // Only calories with room: no tip at all.
        let onlyEnergy = NutritionScoreEngine.score(scoreDay(energy: 2_900, fibre: 40, sugar: 60, saturated: 16, sodium: 2_500,
                                                             isTraining: true))
        #expect(onlyEnergy.mostRoom?.id == .energy)
        #expect(onlyEnergy.mostRoom(where: { $0.id != .energy }) == nil)
        #expect(NutritionScoreCopy.heraTip(onlyEnergy, day: heraToday) == nil)
    }

    @Test func timesCarryTheirOffset() {
        let utcZone = TimeZone(identifier: "UTC") ?? .current
        #expect(HeraScoreFile.timestamp(heraWritten, timeZone: utcZone) == "2030-03-14T07:00:00+00:00")
        #expect(HeraScoreFile.timestamp(heraWritten.addingTimeInterval(0.75), timeZone: vienna) == "2030-03-14T08:00:00+01:00")
        let newYork = TimeZone(identifier: "America/New_York") ?? .current
        #expect(HeraScoreFile.timestamp(heraWritten, timeZone: newYork) == "2030-03-14T03:00:00-04:00")
        let kolkata = TimeZone(identifier: "Asia/Kolkata") ?? .current
        #expect(HeraScoreFile.timestamp(heraWritten, timeZone: kolkata) == "2030-03-14T12:30:00+05:30")
    }

    @Test func weightsAreWholePercentsThatAddUpTo100() {
        #expect(HeraScoreFile.percents([100.0 / 3, 100.0 / 3, 100.0 / 3]) == [34, 33, 33])
        #expect(HeraScoreFile.percents([14.7, 16.8, 5.3, 63.2]) == [15, 17, 5, 63])
        #expect(HeraScoreFile.percents([]) == [])
        #expect(HeraScoreFile.percents([.nan, 50, 50]) == [0, 50, 50])
        for day in [scoreDay(), scoreDay(.running), scoreDay(hasGoals: false, pattern: nil), scoreDay(isTraining: true)] {
            let score = NutritionScoreEngine.score(day)
            guard let entry = HeraScoreFile.entry(day: heraToday, score) else { continue }
            #expect(entry.parts.map(\.weight).reduce(0, +) == 100)
        }
    }

    @Test func textIsEscaped() {
        #expect(HeraScoreFile.json("a \"b\" \\ c\nd") == "\"a \\\"b\\\" \\\\ c\\nd\"")
        #expect(HeraScoreFile.json("Eiweiß – ✓") == "\"Eiweiß – ✓\"")
        #expect(HeraScoreFile.json("\u{1}") == "\"\\u0001\"")
    }

    @Test func neverMoreThan128KB() {
        let parts = NutritionScore.PartID.allCases.map {
            HeraScoreFile.Part(id: $0.rawValue, value: 50, weight: 7, en: String(repeating: "x", count: 24),
                               de: String(repeating: "ü", count: 24))
        }
        let scores = (0..<400).map {
            HeraScoreFile.Score(day: heraToday.adding(days: -$0, calendar: utc), value: 70, confidence: .high, parts: parts)
        }
        let file = HeraScoreFile(appVersion: "1", writtenAt: heraWritten, scores: scores)
        let data = file.data
        #expect(data.count <= HeraScoreFile.maximumBytes)
        #expect(data.count > HeraScoreFile.maximumBytes - 4_000)
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let kept = object?["scores"] as? [[String: Any]] ?? []
        // The newest days stay.
        #expect(kept.last?["day"] as? String == heraToday.rawValue)
        #expect(HeraScoreFile(appVersion: "1", writtenAt: heraWritten, scores: []).text.hasSuffix("\"scores\":[]}\n"))
    }
}
