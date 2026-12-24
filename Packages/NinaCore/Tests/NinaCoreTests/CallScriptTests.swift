import Foundation
import Testing
@testable import NinaCore

/// Round 10: Nina's lines in a check-in – from the diary and the goals only (no Apple Health input
/// at all), "left" without the activity bonus, English and German, numbers a voice reads right,
/// and no word that judges food in either language. Numbers are made up.
@Suite("Check-in lines")
struct CallScriptTests {
    let evening = 20 * 60 + 30

    func input(_ language: CallLanguage = .english, today: CallScript.DayFacts, yesterday: CallScript.DayFacts? = nil,
               minutes: Int? = nil) -> CallScript.Input {
        CallScript.Input(language: language, meals: MealSlot.defaults, minutes: minutes ?? evening, today: today, yesterday: yesterday)
    }

    let breakfastOnly = CallScript.DayFacts(logged: ["breakfast"], energy: 1_580, protein: 100, energyGoal: 2_400, proteinGoal: 160)
    let fullDay = CallScript.DayFacts(logged: ["breakfast", "lunch", "dinner"], energy: 2_100, protein: 150, energyGoal: 2_400,
                                      proteinGoal: 160)

    // MARK: Diary and goals only

    /// The types Nina's words are made from have no place for anything from Apple Health: no
    /// active energy, no bonus, no workouts, no weight.
    @Test func theInputHasNoHealthFields() {
        let words = ["health", "active", "bonus", "burn", "workout", "step", "weight", "heart", "sleep", "body"]
        let types: [Any] = [input(today: breakfastOnly, yesterday: fullDay), breakfastOnly,
                            CallScript.Readback(meals: [], energy: 0), CallPlan.Day(day: AITestData.today)]
        for value in types {
            for child in Mirror(reflecting: value).children {
                let label = (child.label ?? "").lowercased()
                #expect(!words.contains { label.contains($0) }, "\(type(of: value)).\(label)")
            }
        }
    }

    @Test func leftIsTheTargetMinusWhatWasEatenWithoutABonus() {
        let line = CallScript.opening(input(today: breakfastOnly))
        #expect(line.caption == "Hi, it's Nina. Lunch and dinner aren't logged yet. 820\u{00A0}kcal and 60\u{00A0}g protein left. "
            + "What did you have? Just tell me meal by meal – all in one go is fine.")
        #expect(input(today: breakfastOnly).energyLeft == 820)
        // A wrapped caption never ends a line on a number: no plain space before a unit.
        #expect(!line.caption.contains(" kcal") && !line.caption.contains(" g protein"))
        // Nothing left: no "left" at all (never "too much").
        let over = CallScript.DayFacts(logged: ["breakfast"], energy: 2_600, protein: 170, energyGoal: 2_400, proteinGoal: 160)
        #expect(input(today: over).energyLeft == nil)
        #expect(!CallScript.opening(input(today: over)).caption.contains("left"))
        // No target: no "left" either.
        let noGoal = CallScript.DayFacts(logged: ["breakfast"], energy: 600)
        #expect(!CallScript.opening(input(today: noGoal)).caption.contains("left"))
    }

    // MARK: The opening

    @Test func theOpeningSaysWhatIsOpen() {
        let nothing = CallScript.opening(input(today: CallScript.DayFacts(energyGoal: 2_400)))
        #expect(nothing.caption == "Hi, it's Nina. Nothing is logged for today yet. What did you have? "
            + "Just tell me meal by meal – all in one go is fine.")
        let complete = CallScript.opening(input(today: fullDay))
        #expect(complete.caption == "Hi, it's Nina. Today looks complete – 2,100\u{00A0}kcal logged. Anything to add?")
        let little = CallScript.opening(input(today: CallScript.DayFacts(logged: ["breakfast", "lunch", "dinner"], energy: 900,
                                                                         energyGoal: 2_400)))
        #expect(little.caption == "Hi, it's Nina. Today has 900\u{00A0}kcal so far – is anything missing?")
        #expect(little.kind == .opening)
    }

    @Test func yesterdaysOpenMealsWhenYesterdayHasFood() {
        let partly = CallScript.DayFacts(logged: ["breakfast", "lunch"], energy: 1_200, energyGoal: 2_400)
        let line = CallScript.opening(input(today: fullDay, yesterday: partly))
        #expect(line.caption == "Hi, it's Nina. Today looks complete – 2,100\u{00A0}kcal logged. Yesterday's dinner is still open. "
            + "What did you have?")
        let both = CallScript.opening(input(today: breakfastOnly, yesterday: partly))
        #expect(both.caption.contains("Yesterday's dinner is still open too."))
        let german = CallScript.opening(input(.german, today: fullDay, yesterday: partly))
        #expect(german.caption.contains("Von gestern noch offen: Abendessen."))
        // A day with nothing logged at all is a break: Nina doesn't bring it up.
        let empty = CallScript.opening(input(today: fullDay, yesterday: CallScript.DayFacts()))
        #expect(!empty.caption.contains("Yesterday"))
        #expect(input(today: fullDay, yesterday: CallScript.DayFacts()).openYesterday.isEmpty)
    }

    @Test func germanLines() {
        let line = CallScript.opening(input(.german, today: breakfastOnly))
        #expect(line.caption == "Hallo, hier ist Nina. Noch nicht eingetragen: Mittagessen und Abendessen. "
            + "Offen sind noch 820\u{00A0}kcal und 60\u{00A0}g Eiweiß. Was hattest du? Erzähl einfach Mahlzeit für Mahlzeit – alles auf einmal passt.")
        #expect(line.spoken == "Hallo, hier ist Nina. Noch nicht eingetragen: Mittagessen und Abendessen. "
            + "Offen sind noch 820 Kalorien und 60 Gramm Eiweiß. Was hattest du? Erzähl einfach Mahlzeit für Mahlzeit, alles auf einmal passt.")
        #expect(CallScript.line(.done, language: .german).caption == "Erledigt – es steht im Tagebuch. Noch etwas?")
        // Own meal names stay as they are; built-in ones are said in the call's language.
        let own = MealSlot(id: "preworkout", name: "Pre-workout", emoji: "", minutes: 17 * 60)
        #expect(CallScript.mealName(own, language: .german) == "Pre-workout")
        #expect(CallScript.mealName(.lunch, language: .german) == "Mittagessen")
        let renamed = MealSlot(id: "lunch", name: "Jause", emoji: "", minutes: 10 * 60)
        #expect(CallScript.mealName(renamed, language: .english) == "Jause")
    }

    @Test func everyLineHasBothLanguages() {
        for kind in CallLine.Kind.allCases where ![.opening, .readback, .problem].contains(kind) {
            let english = CallScript.line(kind, language: .english)
            let german = CallScript.line(kind, language: .german)
            #expect(!english.caption.isEmpty && !german.caption.isEmpty, "\(kind)")
            #expect(english.caption != german.caption, "\(kind)")
            #expect(english.kind == kind && german.language == .german)
        }
        for problem in CallFlow.Problem.allCases {
            let english = CallScript.problem(problem, language: .english)
            let german = CallScript.problem(problem, language: .german)
            #expect(english.caption != german.caption, "\(problem)")
            #expect(!problem.title.isEmpty)
        }
        // Nina speaks as herself ("I don't have access"), never of "Nina" in the third person.
        let noMicrophone = CallScript.problem(.noMicrophone, language: .english).caption
        #expect(noMicrophone == "I can't hear you – I don't have access to the microphone. You can type instead.")
        #expect(!CallScript.problem(.noMicrophone, language: .german).caption.contains("Nina"))
    }

    // MARK: The readback

    var readback: CallScript.Readback {
        CallScript.Readback(meals: [
            .init(meal: "breakfast", items: ["2 eggs", "toast"], energy: 380),
            .init(meal: "lunch", items: ["Wiener schnitzel with potato salad"], energy: 840),
            .init(meal: "dinner", items: ["Pizza margherita"], energy: 825),
            .init(meal: "snack", items: ["Apple"], energy: 94),
        ], energy: 2_139, leftAfter: 261)
    }

    @Test func numbersAreSpokenCorrectly() {
        let english = CallScript.readback(readback, meals: MealSlot.defaults, language: .english)
        #expect(english.caption == "Breakfast: 2 eggs and toast. Lunch: Wiener schnitzel with potato salad. Dinner: Pizza margherita. "
            + "Snack: Apple. That's 2,140\u{00A0}kcal – 260\u{00A0}kcal left after this. Shall I add it?")
        #expect(english.spoken.contains("That's 2140 calories, 260 calories left after this."))
        // While the review card lists the foods, the caption is only the sum and the question.
        #expect(english.shortCaption == "That's 2,140\u{00A0}kcal – 260\u{00A0}kcal left after this. Shall I add it?")
        #expect(CallScript.opening(input(today: breakfastOnly)).shortCaption == nil)
        let german = CallScript.readback(readback, meals: MealSlot.defaults, language: .german)
        #expect(german.caption.hasPrefix("Frühstück: 2 eggs und toast. Mittagessen:"))
        #expect(german.caption.hasSuffix("Das sind 2.140\u{00A0}kcal – danach sind noch 260\u{00A0}kcal offen. Soll ich das eintragen?"))
        #expect(german.spoken.hasSuffix("Das sind 2140 Kalorien, danach sind noch 260 Kalorien offen. Soll ich das eintragen?"))
        #expect(german.shortCaption == "Das sind 2.140\u{00A0}kcal – danach sind noch 260\u{00A0}kcal offen. Soll ich das eintragen?")
        #expect(CallScript.grouped(2_140, .english) == "2,140")
        #expect(CallScript.grouped(2_140, .german) == "2.140")
        #expect(CallScript.grouped(1_234_567, .german) == "1.234.567")
        #expect(CallScript.grouped(999, .english) == "999")
        #expect(CallScript.grouped(.nan, .english) == "0")
    }

    @Test func readbackOfOtherDaysAndLongMeals() {
        let other = CallScript.Readback(meals: [
            .init(meal: "dinner", dayOffset: -1, items: ["Soup"], energy: 300),
            .init(meal: "snack", items: ["A", "B", "C", "D", "E"], energy: 500),
        ], energy: 800)
        let line = CallScript.readback(other, meals: MealSlot.defaults, language: .english)
        #expect(line.caption == "Yesterday's dinner: Soup. Snack: A, B, C and 2 more. That's 800\u{00A0}kcal. Shall I add it?")
        #expect(line.shortCaption == "That's 800\u{00A0}kcal. Shall I add it?")
        let german = CallScript.readback(other, meals: MealSlot.defaults, language: .german)
        #expect(german.caption.hasPrefix("Gestern, Abendessen: Soup. Snack: A, B, C und 2 weitere."))
    }

    // MARK: Nina's voice in both languages

    /// Every line Nina can say, rendered in both languages.
    var allLines: [CallLine] {
        var lines: [CallLine] = []
        let days = [breakfastOnly, fullDay, CallScript.DayFacts(), CallScript.DayFacts(logged: ["lunch"], energy: 400, energyGoal: 2_400),
                    CallScript.DayFacts(logged: ["breakfast", "lunch", "dinner"], energy: 3_100, energyGoal: 2_400)]
        for language in CallLanguage.allCases {
            for today in days {
                for yesterday in [nil, CallScript.DayFacts(logged: ["breakfast"], energy: 400)] {
                    lines.append(CallScript.opening(input(language, today: today, yesterday: yesterday)))
                }
            }
            lines.append(CallScript.readback(readback, meals: MealSlot.defaults, language: language))
            lines += CallLine.Kind.allCases.map { CallScript.line($0, language: language) }
            lines += CallFlow.Problem.allCases.map { CallScript.problem($0, language: language) }
        }
        return lines
    }

    @Test func noWordThatJudgesFoodInEitherLanguage() {
        for line in allLines {
            #expect(!VoiceLint.isLoaded(line.caption), "\(line.caption)")
            #expect(!VoiceLint.isLoaded(line.caption, patterns: VoiceLint.germanPatterns), "\(line.caption)")
            #expect(!VoiceLint.isLoaded(line.spoken, patterns: VoiceLint.germanPatterns), "\(line.spoken)")
        }
    }

    /// The German list for the check-in's sources (the rest of the app keeps the English list:
    /// German food names are content there).
    @Test(.enabled(if: VoiceLintTests.hasSources, "needs the app's sources next to the package"))
    func theCheckInSourcesPassTheGermanList() throws {
        var files = 0
        var problems: [String] = []
        let folders = ["Packages/NinaCore/Sources/NinaCore/Call", "App/Sources/Call"]
        for folder in folders {
            let url = VoiceLintTests.root.appendingPathComponent(folder, isDirectory: true)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            for file in DesignLint.swiftFiles(in: url) {
                files += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                let hits = VoiceLint.hits(in: text, patterns: VoiceLint.germanPatterns)
                problems += hits.map { "\(DesignLint.relativePath(file, to: VoiceLintTests.root)):\($0.line): \($0.text)" }
            }
        }
        #expect(files >= 5)
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    @Test func theGermanListFindsItsWords() {
        let loaded = ["Heute ist dein Schummeltag", "Das war eine Sünde", "Kein schlechtes Gewissen", "Das kannst du abtrainieren",
                      "Das hast du dir verdient", "Morgen wiedergutmachen", "Mehr Disziplin", "Das ist verboten",
                      "Gönn dir was", "Nur ein Ausrutscher", "Heute zu viel gegessen", "That was too much"]
        for text in loaded {
            #expect(VoiceLint.isLoaded(text, patterns: VoiceLint.germanPatterns), "\(text)")
        }
        let plain = ["Was hattest du?", "Gesünder geht's nicht", "Soll ich das eintragen?", "Zum Frühstück zwei Eier"]
        for text in plain {
            #expect(!VoiceLint.isLoaded(text, patterns: VoiceLint.germanPatterns), "\(text)")
        }
    }
}
