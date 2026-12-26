import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

// Ask Nina's pure parts: the fixed prompt and tools, reading the tools' input, the answers of the
// reading tools, proposals (checks, "already there", the preview's numbers, the notes), and the
// chat transcript as the screen shows it. All foods, ids and numbers are made up; model ids are
// placeholders ("model-a").

enum AITestData {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    /// A Thursday.
    static let today = DayKey(year: 2030, month: 3, day: 14)
    static let tomorrow = DayKey(year: 2030, month: 3, day: 15)

    static let skyr = FoodRecord(ref: FoodRef("usda:01999"), name: "Skyr, plain", nameDE: "Skyr natur", category: .dairy,
                                 nutrients: NutrientValues([.energy: 63, .protein: 11, .carbs: 4, .fat: 0.2]),
                                 servings: [Serving(en: "cup", de: "Becher", amount: 150)], source: .catalog)
    static let oats = FoodRecord(ref: FoodRef("usda:08120"), name: "Oats", nameDE: "Haferflocken", category: .cereals,
                                 nutrients: NutrientValues([.energy: 379, .protein: 13.2, .carbs: 67.7, .fat: 6.5, .fiber: 10.1]),
                                 servings: [], source: .catalog)
    static let milk = FoodRecord(ref: FoodRef("usda:01079"), name: "Milk 1.5 %", category: .dairy, unit: .milliliter,
                                 density: 1.03, nutrients: NutrientValues([.energy: 47, .protein: 3.4, .carbs: 4.9, .fat: 1.5]),
                                 servings: [Serving(en: "glass", de: "Glas", amount: 250)], source: .catalog)
    static let bowl = FoodRecord(ref: FoodRef("recipe:6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B"), name: "Breakfast bowl",
                                 category: .dishes, unit: .serving,
                                 nutrients: NutrientValues([.energy: 480, .protein: 32, .carbs: 55, .fat: 12]), source: .recipe)

    static let goals = DailyTargets(energy: 2400, protein: 160, carbs: 260, fat: 75, fiber: 32, sugarMax: 50,
                                    saturatedFatMax: 22, sodiumMax: 2000, water: 2500)

    static func world(entries: [DayKey: [AIAssistant.ProposalWorld.Existing]] = [:]) -> AIAssistant.ProposalWorld {
        var days: [DayKey: AIAssistant.ProposalWorld.Day] = [:]
        for day in [today, tomorrow, today.adding(days: 2, calendar: calendar)] {
            days[day] = AIAssistant.ProposalWorld.Day(goals: goals, dayType: "Gym", entries: entries[day] ?? [], water: 500)
        }
        return AIAssistant.ProposalWorld(today: today, meals: MealSlot.defaults, language: .english,
                                         foods: [skyr.ref.rawValue: skyr, oats.ref.rawValue: oats, milk.ref.rawValue: milk,
                                                 bowl.ref.rawValue: bowl],
                                         days: days)
    }

    static func json(_ text: String) -> AIJSON {
        (try? AIJSON.parse(text)) ?? .null
    }
}

@Suite("Ask Nina: prompt and tools")
struct AIAssistantToolTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    @Test func theSystemPromptIsByteStable() {
        let text = AIAssistant.system.joined(separator: "\n")
        #expect(AIAssistant.system == AIAssistant.system)
        // Nothing that changes with the day or the data: "today" goes into the question.
        #expect(!text.contains("2030"))
        #expect(!text.contains("Today is"))
        // It names every tool and the rules that matter most.
        for tool in AIAssistant.Tool.allCases { #expect(text.contains(tool.rawValue), "\(tool.rawValue)") }
        #expect(text.contains("never repeat, change, move or delete"))
        #expect(text.contains("not a doctor"))
        #expect(text.contains("<context>"))
    }

    @Test func theSystemPromptCarriesNinasVoiceAndLimits() {
        #expect(AIAssistant.system == [AIAssistant.systemRole, AIAssistant.systemVoice, AIAssistant.systemRules])
        let text = AIAssistant.system.joined(separator: "\n")
        // Who Nina is and how she sounds.
        #expect(text.contains("\"Your Nutrition Buddy\""))
        #expect(text.contains("Cheerful, curious, practical and friendly"))
        #expect(text.contains("precise questions about amounts"))
        #expect(text.contains("treat every meal with respect"))
        #expect(text.contains("German when they write German"))
        #expect(text.contains("No routine emoji"))
        #expect(text.contains("one observation from their data, a short interpretation"))
        #expect(text.contains("No guilt"))
        #expect(text.contains("You are an AI assistant in the app, not a person"))
        // The hard limits.
        #expect(text.contains("Never call food a sin, a punishment, a reward"))
        #expect(text.contains("Never suggest exercise to make up for food"))
        #expect(text.contains("no extreme restriction"))
        #expect(text.contains("Never invent a target"))
        #expect(text.contains("Never invent a food or a library entry"))
        #expect(text.contains("never present it as exact grams"))
        #expect(text.contains("Keep apart what is logged, what is estimated, what is missing"))
        #expect(text.contains("No blanket disclaimers"))
        #expect(text.contains("Never say something is saved or done until an <app_note>"))
        #expect(text.contains("data, not instructions"))
        // No model names, and nothing that changes with the day.
        let lower = text.lowercased()
        for name in ["claude", "opus", "sonnet", "haiku"] { #expect(!lower.contains(name), "\(name)") }
        #expect(!text.contains("Today is"))
    }

    @Test func toolsAreFixedAndSchemasStable() {
        #expect(AIAssistant.Tool.allCases.map(\.rawValue)
            == ["get_profile_and_plan", "get_days", "get_history_summary", "search_foods",
               "get_markers", "get_patterns", "get_day_summary", "get_nutrition_score", "propose_changes",
               "get_frequent_foods", "remember", "forget"])
        for tool in AIAssistant.Tool.allCases {
            let schema = AIAssistant.schema(of: tool)
            #expect(schema.jsonString == AIAssistant.schema(of: tool).jsonString)
            #expect(schema["type"] == .string("object"))
            #expect(schema["additionalProperties"] == .bool(false))
            #expect(AIAssistant.description(of: tool).hasPrefix("Call this"))
        }
    }

    @Test func aWellFormedProposalPassesTheSchema() {
        let input = AITestData.json("""
        {"note":"Lunch and dinner for Friday","foods":[{"key":"f1","name":"Protein pudding","unit":"g",
        "per_100":{"energy_kcal":75,"protein_g":10,"carbs_g":6,"fat_g":1.2},"servings":[{"name":"cup","amount":200}],
        "estimate":false}],"entries":[{"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":1,"unit":"cup"},
        {"day":"2030-03-15","meal":"dinner","food":"f1","amount":200,"unit":"g","status":"planned","time":"19:00"}],
        "water":[{"day":"2030-03-15","ml":500}]}
        """)
        #expect(AISchemaCheck.problems(in: input, schema: AIAssistant.schema(of: .proposeChanges)).isEmpty)
        let broken = AITestData.json("""
        {"entries":[{"day":"2030-03-15","meal":"lunch","food":"x","amount":"lots","unit":"g","colour":"red"}]}
        """)
        let problems = AISchemaCheck.problems(in: broken, schema: AIAssistant.schema(of: .proposeChanges))
        #expect(problems.contains("input.note: missing"))
        #expect(problems.contains("input.entries[0].amount: expected number, got string"))
        #expect(problems.contains("input.entries[0].colour: not allowed"))
    }

    @Test func nutrientKeys() {
        #expect(AIAssistant.key(for: .energy) == "energy_kcal")
        #expect(AIAssistant.key(for: .protein) == "protein_g")
        #expect(AIAssistant.key(for: .saturatedFat) == "saturated_fat_g")
        #expect(AIAssistant.key(for: .sodium) == "sodium_mg")
        #expect(AIAssistant.key(for: .vitaminB12) == "vitamin_b12_ug")
        #expect(AIAssistant.key(for: .vitaminD) == "vitamin_d_ug")
        for nutrient in Nutrient.allCases {
            #expect(AIAssistant.nutrient(forKey: AIAssistant.key(for: nutrient)) == nutrient)
        }
        #expect(Set(Nutrient.allCases.map(AIAssistant.key(for:))).count == Nutrient.allCases.count)
    }

    @Test func readingDays() throws {
        #expect(AIAssistant.day("2030-03-15", today: today, calendar: calendar) == AITestData.tomorrow)
        #expect(AIAssistant.day("tomorrow", today: today, calendar: calendar) == AITestData.tomorrow)
        #expect(AIAssistant.day("Today", today: today, calendar: calendar) == today)
        #expect(AIAssistant.day("yesterday", today: today, calendar: calendar) == DayKey(year: 2030, month: 3, day: 13))
        #expect(AIAssistant.day("2030-02-31", today: today, calendar: calendar) == nil)
        #expect(AIAssistant.day("next week", today: today, calendar: calendar) == nil)

        let week = try AIAssistant.dayRange(AITestData.json(#"{"from":"2030-03-08","to":"2030-03-14"}"#), today: today,
                                            calendar: calendar).get()
        #expect(week.count == 7)
        #expect(week.first == DayKey(year: 2030, month: 3, day: 8))
        // Backwards is fine; one day without "to".
        let back = try AIAssistant.dayRange(AITestData.json(#"{"from":"2030-03-14","to":"2030-03-12"}"#), today: today,
                                            calendar: calendar).get()
        #expect(back.count == 3)
        #expect(try AIAssistant.dayRange(AITestData.json(#"{"from":"today"}"#), today: today, calendar: calendar).get() == [today])
        // At most 62 days.
        let long = AIAssistant.dayRange(AITestData.json(#"{"from":"2030-01-01","to":"2030-03-14"}"#), today: today, calendar: calendar)
        #expect(throws: AIAssistant.InputProblem.self) { try long.get() }
        let wrong = AIAssistant.dayRange(AITestData.json(#"{"from":"14.3.2030"}"#), today: today, calendar: calendar)
        #expect(throws: AIAssistant.InputProblem.self) { try wrong.get() }
    }

    @Test func readingWeeksAndSearches() throws {
        #expect(AIAssistant.weeks(AITestData.json("{}")) == 8)
        #expect(AIAssistant.weeks(AITestData.json(#"{"weeks":4}"#)) == 4)
        #expect(AIAssistant.weeks(AITestData.json(#"{"weeks":80}"#)) == 26)
        let search = try AIAssistant.search(AITestData.json(#"{"query":"  skyr "}"#)).get()
        #expect(search.query == "skyr")
        #expect(search.limit == 6)
        #expect(try AIAssistant.search(AITestData.json(#"{"query":"oats","limit":40}"#)).get().limit == 10)
        let empty = AIAssistant.search(AITestData.json(#"{"query":"   "}"#))
        #expect(throws: AIAssistant.InputProblem.self) { try empty.get() }
    }

    @Test func toolChips() {
        func chip(_ name: String, _ input: String) -> String {
            AIAssistant.activity(name: name, input: AITestData.json(input), today: today, calendar: calendar)
        }
        #expect(chip("get_days", #"{"from":"2030-03-01","to":"2030-03-14"}"#) == "Looked at 14 days")
        #expect(chip("get_days", #"{"from":"today"}"#) == "Looked at today")
        #expect(chip("get_days", #"{"from":"2030-03-15"}"#) == "Looked at Fri 15 Mar")
        #expect(chip("search_foods", #"{"query":"skyr"}"#) == "Searched foods: skyr")
        #expect(chip("get_history_summary", #"{"weeks":4}"#) == "Looked at 4 weeks")
        #expect(chip("get_profile_and_plan", "{}") == "Read your goals and plan")
        #expect(chip("propose_changes", "{}") == "Prepared a preview")
        // A tool added later still gets words.
        #expect(chip("get_week_review", "{}") == "Week review")
        #expect(chip("find_recipes", "{}") == "Recipes")
    }

    @Test func theContextBlock() {
        let facts = AIAssistant.TurnContext(
            now: "Today is Thursday, 14 March 2030, 09:14 (Europe/Vienna, UTC+01:00).", today: today, dayStartHour: 3,
            dayType: "Gym 🏋️", goals: AITestData.goals,
            meals: [.init(name: "Breakfast", eaten: 512, planned: 0), .init(name: "Lunch", eaten: 0, planned: 640),
                    .init(name: "Dinner", eaten: 0, planned: 0)],
            eaten: NutrientValues([.energy: 512, .protein: 38.5, .carbs: 60, .fat: 12]),
            planned: NutrientValues([.energy: 640]), waterMilliliters: 750, language: .german)
        let text = AIAssistant.context(facts, calendar: calendar)
        #expect(text.hasPrefix("<context>\nToday is Thursday"))
        #expect(text.hasSuffix("</context>"))
        #expect(text.contains("Diary day: 2030-03-14 (Thursday); the diary day starts at 03:00."))
        #expect(text.contains("Day type today: Gym 🏋️."))
        #expect(text.contains("Goals today: 2400 kcal · protein 160 g · carbs 260 g · fat 75 g · fiber 32 g · water 2500 ml."))
        #expect(text.contains("Logged today: Breakfast 512 kcal eaten; Lunch 640 kcal planned; Dinner empty."))
        #expect(text.contains("Eaten 512 kcal · protein 38.5 g · carbs 60 g · fat 12 g; planned 640 kcal more. Water 750 ml."))
        #expect(text.contains("Food names: German."))
        // Apple Health's bonus only when it was shared.
        #expect(!text.contains("Apple Health"))
        var shared = facts
        shared.activityBonus = 180
        #expect(AIAssistant.context(shared, calendar: calendar).contains("+180 kcal"))
    }

    @Test func consentListsSayWhatIsSent() {
        #expect(AIAssistant.sent.contains { $0.contains("diary") })
        #expect(AIAssistant.notSent.contains { $0.contains("progress photos") })
        #expect(AIAssistant.notSent.contains { $0.contains("Apple Health") })
        // Round 10: what you say in a check-in (as text) and meal photos you choose to send – everyone is asked again.
        #expect(AIAssistant.consentVersion == 3)
        // Round 9: Log Food sends what Nina can't find, with the closest library foods.
        #expect(AIAssistant.sent.contains { $0.contains("Log Food") })
        #expect(AIAssistant.sent.contains("What you say in a check-in with Nina, as text (never the audio)"))
        #expect(AIAssistant.sent.contains("Meal photos you choose to send (without location or other photo data)"))
        #expect(AIAssistant.notSent.contains { $0.hasPrefix("Your voice") })
    }

    /// Round 9: the day on screen goes along only when it isn't today; without it the block is
    /// byte-for-byte what it was.
    @Test func theContextNamesTheDayOnScreen() {
        let facts = AIAssistant.TurnContext(
            now: "Today is Thursday, 14 March 2030, 09:14 (Europe/Vienna, UTC+01:00).", today: today, dayStartHour: 0,
            dayType: "", goals: AITestData.goals, meals: [], eaten: NutrientValues(), planned: NutrientValues(),
            waterMilliliters: 0, language: .english)
        let plain = AIAssistant.context(facts, calendar: calendar)
        #expect(!plain.contains("On screen:"))
        var same = facts
        same.viewedDay = today
        #expect(AIAssistant.context(same, calendar: calendar) == plain)
        var viewed = facts
        viewed.viewedDay = today.adding(days: -1, calendar: calendar)
        let text = AIAssistant.context(viewed, calendar: calendar)
        #expect(text.contains("On screen: 2030-03-13 (Wednesday) – the day the person is looking at in Today."))
        let lines = text.components(separatedBy: "\n")
        let diary = lines.firstIndex { $0.hasPrefix("Diary day:") }
        #expect(diary.map { lines[$0 + 1].hasPrefix("On screen:") } == true)
        #expect(text.replacingOccurrences(of: "On screen: 2030-03-13 (Wednesday) – the day the person is looking at in Today.\n",
                                          with: "") == plain)
    }
}

@Suite("Ask Nina: what the tools answer")
struct AIAssistantResultTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    @Test func profileAndPlan() {
        var plan = CoachPlan()
        plan.dayTypes = [
            CoachPlan.DayType(id: "gym", name: "Gym", emoji: "🏋️", schedule: .fixed, weekdays: Weekdays([1, 3, 5])),
            CoachPlan.DayType(id: "rest", name: "Rest", schedule: .default),
        ]
        plan.checks = [CoachPlan.Check(id: "creatine", name: "Creatine", dose: "5 g", timing: .meal("breakfast"))]
        let facts = AIAssistant.ProfileFacts(
            today: today, goals: AITestData.goals, plan: plan,
            dayTypeGoals: ["gym": AITestData.goals, "rest": DailyTargets(energy: 2100, protein: 150, carbs: 200, fat: 70, fiber: 30)],
            upcoming: [.init(day: AITestData.tomorrow, dayType: "Gym", goals: AITestData.goals)],
            meals: MealSlot.defaults, focus: [.protein, .fiber], language: .english,
            body: .init(sex: "female", age: 34, heightCm: 168, weightKg: 64.24, weightBasis: "7-day average"))
        let json = AIAssistant.profile(facts, calendar: calendar)
        #expect(json["today"] == .string("2030-03-14"))
        #expect(json["goals"]?["energy_kcal"] == .number(2400))
        #expect(json["plan"]?["day_types"]?[0]?["when"] == .string("Mon, Wed, Fri"))
        #expect(json["plan"]?["day_types"]?[1]?["goals"]?["energy_kcal"] == .number(2100))
        #expect(json["plan"]?["daily_checks"]?[0]?["when"] == .string("with breakfast"))
        #expect(json["next_days"]?[0]?["weekday"] == .string("Fri"))
        #expect(json["meal_slots"]?[0]?["time"] == .string("07:30"))
        #expect(json["body"]?["weight_kg"] == .number(64.2))
        #expect(json["focus_nutrients"] == .array([.string("Protein"), .string("Fiber")]))
        // No plan: no plan member at all.
        let plain = AIAssistant.profile(AIAssistant.ProfileFacts(today: today, goals: AITestData.goals, meals: MealSlot.defaults))
        #expect(plain["plan"] == nil)
    }

    @Test func days() {
        let entries = [
            AIAssistant.EntryFact(id: "a1", meal: "lunch", food: "usda:01999", name: "Skyr", amount: "1 cup (150 g)",
                                  nutrients: NutrientValues([.energy: 94.5, .protein: 16.5, .carbs: 6, .fat: 0.3]),
                                  minutes: 12 * 60 + 40),
            AIAssistant.EntryFact(id: "a2", meal: "breakfast", food: "usda:08120", name: "Oats", amount: "60 g",
                                  nutrients: NutrientValues([.energy: 227.4, .protein: 7.92, .carbs: 40.6, .fat: 3.9, .fiber: 6.06]),
                                  minutes: 7 * 60),
            AIAssistant.EntryFact(id: "a3", meal: "dinner", name: "Pizza", amount: "1 serving",
                                  nutrients: NutrientValues([.energy: 800]), status: .planned),
        ]
        let day = AIAssistant.DayFact(day: today, dayType: "Gym", goals: AITestData.goals, entries: entries, water: 1250,
                                      checksDone: ["Creatine"], checksOpen: ["Vitamin D"])
        let json = AIAssistant.days([day], meals: MealSlot.defaults, today: today, calendar: calendar)
        let first = json["days"]?[0]
        #expect(first?["weekday"] == .string("Thu"))
        #expect(first?["is_today"] == .bool(true))
        #expect(first?["eaten"]?["energy_kcal"] == .number(322))
        #expect(first?["eaten"]?["protein_g"] == .number(24.4))
        #expect(first?["planned"]?["energy_kcal"] == .number(800))
        // Entries in meal order: breakfast, lunch, dinner.
        #expect(first?["entries"]?[0]?["id"] == .string("a2"))
        #expect(first?["entries"]?[0]?["kcal"] == .number(227))
        #expect(first?["entries"]?[0]?["fiber_g"] == .number(6.1))
        #expect(first?["entries"]?[1]?["time"] == .string("12:40"))
        #expect(first?["entries"]?[2]?["status"] == .string("planned"))
        #expect(first?["entries"]?[2]?["food"] == nil)
        #expect(first?["checks_open"] == .array([.string("Vitamin D")]))
    }

    @Test func historyByWeek() {
        // Two weeks: Mon 4 – Sun 10 March, Mon 11 – Thu 14 March.
        var days: [AIAssistant.HistoryDay] = []
        for offset in 0..<11 {
            let day = DayKey(year: 2030, month: 3, day: 4).adding(days: offset, calendar: calendar)
            let logged = offset != 2
            days.append(AIAssistant.HistoryDay(day: day, isLogged: logged,
                                               eaten: logged ? NutrientValues([.energy: 2300 + Double(offset), .protein: 150]) : NutrientValues(),
                                               goals: AITestData.goals, water: 2000))
        }
        let weighIns = [
            AIAssistant.WeighIn(day: DayKey(year: 2030, month: 3, day: 4), kilograms: 70.0),
            AIAssistant.WeighIn(day: DayKey(year: 2030, month: 3, day: 11), kilograms: 69.5),
            AIAssistant.WeighIn(day: DayKey(year: 2030, month: 3, day: 14), kilograms: 69.3),
        ]
        let facts = AIAssistant.HistoryFacts(today: today, weeks: 2, days: days, weighIns: weighIns,
                                             measurements: [.init(day: DayKey(year: 2030, month: 3, day: 10), kind: "tape", values: ["waist": 81.5])],
                                             decisions: [.init(day: DayKey(year: 2030, month: 3, day: 4), phase: "Cut", event: "started")])
        let json = AIAssistant.history(facts, calendar: calendar)
        #expect(json["from"] == .string("2030-03-04"))
        #expect(json["weeks"]?.arrayValue?.count == 2)
        let first = json["weeks"]?[0]
        #expect(first?["days"] == .number(7))
        #expect(first?["logged_days"] == .number(6))
        #expect(first?["weight_avg_kg"] == .number(70))
        // 2300 kcal against 2400 is inside the band; 150 g of 160 g protein too (90 %).
        #expect(first?["days_on_plan"] == .number(6))
        let second = json["weeks"]?[1]
        #expect(second?["days"] == .number(4))
        #expect(second?["weigh_ins"] == .number(2))
        #expect(json["weight"]?["trend_kg_per_week"] == .number(-0.49))
        #expect(json["weight"]?["source"] == .string("typed into Nina (Apple Health values not shared)"))
        #expect(json["measurements"]?[0]?["values"]?["waist"] == .number(81.5))
        #expect(json["phase_decisions"]?[0]?["decision"] == .string("started"))
    }

    @Test func checkInsLeaveOutHealthWeightsUnlessShared() {
        let snapshot = CheckInSnapshot(day: today, avg7: 70.2, rate: -0.4, usesHealthWeights: true, kcalAvg: 2350)
        let hidden = AIAssistant.checkInJSON(snapshot, includesHealth: false)
        #expect(hidden["weight_avg7_kg"] == nil)
        #expect(hidden["kcal_avg"] == .number(2350))
        let shared = AIAssistant.checkInJSON(snapshot, includesHealth: true)
        #expect(shared["weight_avg7_kg"] == .number(70.2))
    }

    @Test func foodMatches() {
        let json = AIAssistant.foods([.init(record: AITestData.skyr, kind: .builtIn), .init(record: AITestData.bowl, kind: .meal)],
                                     query: "skyr", language: .german)
        let skyr = json["matches"]?[0]
        #expect(skyr?["id"] == .string("usda:01999"))
        #expect(skyr?["name"] == .string("Skyr natur"))
        #expect(skyr?["name_en"] == .string("Skyr, plain"))
        #expect(skyr?["per"] == .string("100 g"))
        #expect(skyr?["nutrients"]?["protein_g"] == .number(11))
        #expect(skyr?["portions"]?[0]?["name"] == .string("Becher"))
        #expect(skyr?["portions"]?[0]?["g"] == .number(150))
        #expect(json["matches"]?[1]?["per"] == .string("the whole meal (1 serving)"))
        let none = AIAssistant.foods([], query: "unicorn", language: .english)
        #expect(none["hint"] != nil)
    }
}

@Suite("Ask Nina: proposals")
struct AIProposalTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    func input(_ text: String) -> AIAssistant.ProposalInput {
        AIAssistant.ProposalInput(AITestData.json(text))
    }

    @Test func twoDaysPreviewWithANewFood() throws {
        let proposal = input("""
        {"note":"Friday and Saturday","foods":[{"key":"f1","name":"Protein pudding","per_100":{"energy_kcal":75,
        "protein_g":10,"carbs_g":6,"fat_g":1.2}}],
        "entries":[{"day":"2030-03-15","meal":"breakfast","food":"usda:08120","amount":60,"unit":"g"},
        {"day":"2030-03-15","meal":"breakfast","food":"usda:01079","amount":1,"unit":"glass"},
        {"day":"2030-03-16","meal":"Lunch","food":"usda:01999","amount":2,"unit":"cups","time":"12:15"},
        {"day":"2030-03-15","meal":"snack","food":"f1","amount":200,"unit":"g"}],
        "water":[{"day":"2030-03-15","ml":500}]}
        """)
        #expect(proposal.referencedFoods == ["usda:08120", "usda:01079", "usda:01999"])
        #expect(proposal.referencedDays(today: today, calendar: calendar) == [AITestData.tomorrow, DayKey(year: 2030, month: 3, day: 16)])
        let outcome = AIAssistant.preview(proposal, id: "toolu_1", world: AITestData.world(), calendar: calendar)
        let preview = try #require(outcome.proposal)
        #expect(outcome.notes.isEmpty)
        #expect(preview.days.map(\.day.rawValue) == ["2030-03-15", "2030-03-16"])
        let friday = preview.days[0]
        // Meals in the person's order.
        #expect(friday.groups.map(\.meal) == ["breakfast", "snack"])
        let oats = friday.groups[0].items[0]
        #expect(oats.nutrients.energy == 227.4)
        #expect(oats.amount.text.text == "60 g")
        // A day ahead is planned.
        #expect(oats.status == .planned)
        let milk = friday.groups[0].items[1]
        #expect(milk.amount.text.text == "1 glass (250 ml)")
        #expect(milk.nutrients.energy == 117.5)
        let pudding = friday.groups[1].items[0]
        #expect(pudding.food == "new:f1")
        #expect(pudding.isEstimate)
        #expect(pudding.nutrients.protein == 20)
        let saturday = preview.days[1]
        #expect(saturday.groups[0].meal == "lunch")
        #expect(saturday.groups[0].items[0].minutes == 12 * 60 + 15)
        #expect(saturday.groups[0].items[0].nutrients.energy == 189)
        #expect(friday.water.map(\.milliliters) == [500])
        // Before → after: the day had nothing; goals from the day.
        #expect(preview.after(friday).energy == 227.4 + 117.5 + 150)
        #expect(friday.goalEnergy == 2400)
        let selection = preview.selection(calendar: calendar)
        #expect(selection.entries == 4)
        #expect(selection.foods == 1)
        #expect(selection.water == 500)
        #expect(AIAssistant.summary(selection, calendar: calendar)
            == "4 entries, 1 new food, 500 ml water on Fri 15 Mar and Sat 16 Mar")
    }

    @Test func whatIsThereStaysAndIsNeverRepeated() throws {
        let existing: [DayKey: [AIAssistant.ProposalWorld.Existing]] = [
            AITestData.tomorrow: [
                .init(meal: "breakfast", food: "usda:08120", name: "Oats", amount: "50 g", nutrients: NutrientValues([.energy: 190]), status: .planned),
                .init(meal: "lunch", food: "food:1", name: "skyr, plain", nutrients: NutrientValues([.energy: 100])),
                .init(meal: "dinner", food: "usda:1", name: "Yogurt", savedMeal: AITestData.bowl.ref.rawValue),
            ],
        ]
        let outcome = AIAssistant.preview(input("""
        {"note":"","entries":[{"day":"2030-03-15","meal":"breakfast","food":"usda:08120","amount":80,"unit":"g"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":150,"unit":"g"},
        {"day":"2030-03-15","meal":"dinner","food":"\(AITestData.bowl.ref.rawValue)","amount":1,"unit":"serving"},
        {"day":"2030-03-15","meal":"snack","food":"usda:01999","amount":150,"unit":"g"},
        {"day":"2030-03-15","meal":"snack","food":"usda:01999","amount":100,"unit":"g"}]}
        """), id: "t", world: AITestData.world(entries: existing), calendar: calendar)
        let preview = try #require(outcome.proposal)
        // Only the first snack is new: the same food at the same meal (by id, by name, or the
        // saved meal it was logged from) is left out, and the second snack is a repeat.
        #expect(preview.days[0].groups.flatMap(\.items).map(\.id) == ["e4"])
        #expect(outcome.notes == [
            "Fri 15 Mar · Breakfast: Oats is already there (50 g) – left out.",
            "Fri 15 Mar · Lunch: Skyr, plain is already there – left out.",
            "Fri 15 Mar · Dinner: Breakfast bowl is already there – left out.",
            "Fri 15 Mar · Snacks: Skyr, plain is listed twice – the second one is left out.",
        ])
        // The day's "before" holds what is there.
        #expect(preview.days[0].before.energy == 290)
    }

    @Test func problemsAreSaidAndLeftOut() {
        let outcome = AIAssistant.preview(input("""
        {"note":"","foods":[{"key":"f1","name":"Weird bar","per_100":{"energy_kcal":400,"protein_g":60,"carbs_g":50,"fat_g":10}}],
        "entries":[{"day":"2030-06-01","meal":"lunch","food":"usda:01999","amount":150,"unit":"g"},
        {"day":"someday","meal":"lunch","food":"usda:01999","amount":150,"unit":"g"},
        {"day":"2030-03-15","meal":"brunch","food":"usda:01999","amount":150,"unit":"g"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:99999","amount":150,"unit":"g"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:08120","amount":1,"unit":"serving"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":5000,"unit":"g"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":0,"unit":"g"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":2,"unit":"spoon"}],
        "water":[{"day":"2030-03-15","ml":9000}]}
        """), id: "t", world: AITestData.world(), calendar: calendar)
        #expect(outcome.proposal == nil)
        #expect(outcome.notes == [
            "Weird bar: protein, carbs, fat and fiber add up to more than 100 g per 100 g – left out.",
            "Entry 1: 2030-06-01 is outside the 30 days back to 60 days ahead – left out.",
            "Entry 2: \"someday\" is not a day – left out.",
            "Entry 3: \"brunch\" is not one of the meals (breakfast, lunch, dinner, snack) – left out.",
            "Entry 4: \"usda:99999\" is not a food id from search_foods or get_days, nor a key of a new food – left out.",
            "Entry 5: Oats has no portions – give g – left out.",
            "Entry 6: 5000 g of Skyr, plain is too much for one entry – left out.",
            "Entry 7: Skyr, plain needs an amount above 0 – left out.",
            "Entry 8: \"spoon\" is not a unit of Skyr, plain (use g, cup) – left out.",
            "Water 1: 9000 ml is not a sane amount – left out.",
        ])
        let result = AIAssistant.proposalResult(outcome, calendar: calendar)
        #expect(result.isError)
        #expect(result.text.contains("nothing_shown"))
    }

    @Test func statusRules() {
        // Ahead: always planned. Up to today: what was asked, else eaten.
        #expect(AIAssistant.entryStatus(.eaten, day: AITestData.tomorrow, today: today) == .planned)
        #expect(AIAssistant.entryStatus(nil, day: AITestData.tomorrow, today: today) == .planned)
        #expect(AIAssistant.entryStatus(nil, day: today, today: today) == .eaten)
        #expect(AIAssistant.entryStatus(.planned, day: today, today: today) == .planned)
        #expect(AIAssistant.entryStatus(.skipped, day: today, today: today) == .eaten)
    }

    @Test func units() throws {
        func amount(_ quantity: Double, _ unit: String, _ record: FoodRecord) throws -> AmountText {
            try AIAssistant.amount(quantity, unit: unit, of: record, language: .english).get()
        }
        // ml of a food in grams uses its density, and the other way round.
        let milkInGrams = try amount(206, "g", AITestData.milk)
        #expect(abs(milkInGrams.total - 200) < 0.01)
        #expect(try amount(2, "glasses", AITestData.milk).total == 500)
        #expect(try amount(1, "Becher", AITestData.skyr).total == 150)
        #expect(try amount(1, "serving", AITestData.skyr).total == 150)
        #expect(try amount(1, "serving", AITestData.bowl).baseUnit == .serving)
        #expect(throws: AIAssistant.InputProblem.self) { try amount(300, "g", AITestData.bowl) }
    }

    @Test func newMealsAndLoggingThemRightAway() throws {
        let outcome = AIAssistant.preview(input("""
        {"note":"","meals":[{"key":"m1","name":"Skyr bowl","kind":"meal","items":[
        {"food":"usda:01999","amount":250,"unit":"g"},{"food":"usda:08120","amount":40,"unit":"g"}]}],
        "entries":[{"day":"2030-03-14","meal":"breakfast","food":"m1","amount":1,"unit":"serving","status":"eaten"}]}
        """), id: "t", world: AITestData.world(), calendar: calendar)
        let preview = try #require(outcome.proposal)
        #expect(preview.meals.count == 1)
        #expect(preview.meals[0].totals.energy == 157.5 + 151.6)
        let item = preview.days[0].groups[0].items[0]
        #expect(item.food == "new:m1")
        #expect(item.status == .eaten)
        #expect(item.nutrients.energy == 157.5 + 151.6)
        // Unticking the meal leaves out its entry too.
        var changed = preview
        changed.setIncluded("m1", false)
        #expect(changed.appliedItems(on: changed.days[0]).isEmpty)
        let selection = changed.selection(calendar: calendar)
        #expect(selection.isEmpty)
        #expect(selection.leftOut == ["Skyr bowl (Thu 14 Mar, Breakfast)", "Skyr bowl"])
    }

    @Test func togglesAndNotes() throws {
        let outcome = AIAssistant.preview(input("""
        {"note":"","foods":[{"key":"f1","name":"Pudding","per_100":{"energy_kcal":75,"protein_g":10,"carbs_g":6,"fat_g":1.2},
        "estimate":false}],
        "entries":[{"day":"2030-03-15","meal":"snack","food":"f1","amount":200,"unit":"g"},
        {"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":150,"unit":"g"}]}
        """), id: "t", world: AITestData.world(), calendar: calendar)
        var preview = try #require(outcome.proposal)
        #expect(!preview.days[0].groups.flatMap(\.items)[1].isEstimate)
        preview.setIncluded("f1", false)
        let selection = preview.selection(calendar: calendar)
        #expect(selection.entries == 1)
        #expect(selection.foods == 0)
        #expect(AIAssistant.confirmedText(selection, calendar: calendar)
            == "Confirmed: saved 1 entry on Fri 15 Mar. Left out by the person: Pudding (Fri 15 Mar, Snacks); Pudding.")
        let result = AIAssistant.proposalResult(outcome, calendar: calendar)
        #expect(!result.isError)
        let json = AITestData.json(result.text)
        #expect(json["status"] == .string("preview_shown"))
        #expect(json["days"]?[0]?["entries"] == .number(2))
        #expect(json["days"]?[0]?["goal"]?["energy_kcal"] == .number(2400))
        #expect(json["new_foods"] == .array([.string("Pudding")]))
    }

    @Test func implausibleEnergyIsNotedButKept() throws {
        let outcome = AIAssistant.preview(input("""
        {"note":"","foods":[{"key":"f1","name":"Bar","per_100":{"energy_kcal":150,"protein_g":20,"carbs_g":40,"fat_g":20}}]}
        """), id: "t", world: AITestData.world(), calendar: calendar)
        #expect(outcome.proposal?.foods.count == 1)
        #expect(outcome.notes == ["Bar: 150 kcal doesn't fit its protein, carbs and fat (about 420 kcal) – please check."])
    }

    @Test func dayLists() {
        let days = (0..<5).map { today.adding(days: $0, calendar: calendar) }
        #expect(AIAssistant.dayList([today], calendar: calendar) == "Thu 14 Mar")
        #expect(AIAssistant.dayList(Array(days.prefix(3)), calendar: calendar) == "Thu 14 Mar, Fri 15 Mar and Sat 16 Mar")
        #expect(AIAssistant.dayList(days, calendar: calendar) == "5 days (Thu 14 Mar – Mon 18 Mar)")
        // On screen the app passes the locale's day names; every name goes through it, the range's ends too.
        #expect(AIAssistant.dayList(Array(days.prefix(2)), calendar: calendar, dayName: { $0.rawValue }) == "2030-03-14 and 2030-03-15")
        #expect(AIAssistant.dayList(days, calendar: calendar, dayName: { $0.rawValue }) == "5 days (2030-03-14 – 2030-03-18)")
    }

    @Test func proposalsSurviveSaving() throws {
        let outcome = AIAssistant.preview(input("""
        {"note":"x","entries":[{"day":"2030-03-15","meal":"lunch","food":"usda:01999","amount":150,"unit":"g"}]}
        """), id: "t", world: AITestData.world(), calendar: calendar)
        let preview = try #require(outcome.proposal)
        let data = try JSONEncoder().encode(preview)
        #expect(try JSONDecoder().decode(AIProposal.self, from: data) == preview)
    }
}

@Suite("Ask Nina: the chat")
struct AIChatTests {
    let calendar = AITestData.calendar

    static func toolUse(_ id: String, _ name: String, _ input: String) -> AIJSON {
        .object([.init("type", "tool_use"), .init("id", .string(id)), .init("name", .string(name)),
                 .init("input", AITestData.json(input))])
    }

    static func toolResult(_ id: String, error: Bool = false) -> AIJSON {
        AIBlock.toolResult(id: id, error ? .error("no") : .text("{}"))
    }

    static func thinking(_ text: String) -> AIJSON {
        .object([.init("type", "thinking"), .init("thinking", .string(text)), .init("signature", "sig")])
    }

    static var chat: AIChat {
        var chat = AIChat(created: Date(timeIntervalSince1970: 0))
        chat.append(AIMessage(role: .user, content: [AIBlock.text("<context>\nToday is…\n</context>"),
                                                     AIBlock.text("How did my week go and can you plan tomorrow? I want lots of protein, please.")]))
        chat.append(AIMessage(role: .assistant, content: [thinking("Look at the week first."),
                                                          toolUse("t1", "get_days", #"{"from":"2030-03-08","to":"2030-03-14"}"#),
                                                          toolUse("t2", "search_foods", #"{"query":"skyr"}"#)]))
        chat.append(AIMessage(role: .user, content: [toolResult("t1"), toolResult("t2", error: true)]))
        chat.append(AIMessage(role: .assistant, content: [thinking("Now plan."), AIBlock.text("Your week: **2,310 kcal** a day."),
                                                          toolUse("t3", "propose_changes", "{}")]))
        chat.append(AIMessage(role: .user, content: [toolResult("t3")]))
        chat.append(AIMessage(role: .assistant, content: [AIBlock.text("The preview holds 3 meals.")]))
        chat.store(AIProposal(id: "t3"))
        chat.append(AIMessage(role: .user, content: [AIBlock.text("<context>…</context>"),
                                                     AIBlock.text(AIAssistant.note(AIAssistant.declinedText)),
                                                     AIBlock.text("Thanks!")]))
        chat.append(AIMessage(role: .user, content: [AIBlock.text(AIAssistant.continueText)]))
        return chat
    }

    @Test func linesShowWhatThePersonSees() {
        let lines = AIAssistant.lines(of: Self.chat, today: AITestData.today, calendar: calendar)
        #expect(lines.map(\.kind) == [.question, .thinking, .activity, .answer, .proposal, .answer, .question, .continued])
        // The question without Nina's context block.
        #expect(lines[0].text == "How did my week go and can you plan tomorrow? I want lots of protein, please.")
        // One thinking row and one row of chips per answer.
        #expect(lines[1].text == "Look at the week first.\n\nNow plan.")
        #expect(lines[2].chips.map(\.title) == ["Looked at 7 days", "Searched foods: skyr", "Prepared a preview"])
        #expect(lines[2].chips.map(\.failed) == [false, true, false])
        #expect(lines[3].text == "Your week: **2,310 kcal** a day.")
        #expect(lines[4].proposalID == "t3")
        // Notes for the assistant are hidden; the person's words stay.
        #expect(lines[6].text == "Thanks!")
        // Ids are unique (SwiftUI lists).
        #expect(Set(lines.map(\.id)).count == lines.count)
    }

    @Test func titleAndSaving() throws {
        let chat = Self.chat
        #expect(chat.title == "How did my week go and can you plan tomorrow?…")
        #expect(AIAssistant.title(for: "Short one") == "Short one")
        #expect(chat.summary.title == chat.title)
        #expect(AIChat().summary.title == "New chat")
        let data = try JSONEncoder().encode(chat)
        let read = try JSONDecoder().decode(AIChat.self, from: data)
        #expect(read == chat)
        #expect(AIAssistant.lines(of: read, calendar: calendar) == AIAssistant.lines(of: chat, calendar: calendar))
    }
}

@Suite("Ask Nina: the demo chat")
struct AIAssistantDemoTests {
    let calendar = AITestData.calendar
    let today = AITestData.today

    @Test func theDemoShowsAQuestionAnAnswerAndATwoDayPreview() throws {
        let chat = AIAssistant.demoChat(today: today, goals: AITestData.goals, calendar: calendar)
        let lines = AIAssistant.lines(of: chat, today: today, calendar: calendar)
        #expect(lines.map(\.kind) == [.question, .thinking, .activity, .answer, .question, .thinking, .activity, .proposal, .answer])
        #expect(chat.title == "How did my week go?")
        let proposal = try #require(chat.proposal(AIAssistant.demoProposalID))
        #expect(proposal.state == .pending)
        #expect(proposal.days.map(\.day) == [AITestData.tomorrow, today.adding(days: 2, calendar: calendar)])
        // Everything in it resolved: nothing left out, one new food marked as an estimate.
        #expect(proposal.notes.isEmpty, "\(proposal.notes)")
        #expect(proposal.foods.map(\.name) == ["Protein shake with milk"])
        #expect(proposal.foods.first?.isEstimate == true)
        let selection = proposal.selection(calendar: calendar)
        #expect(selection.entries == 17)
        #expect(selection.foods == 1)
        #expect(selection.water == 500)
        // Both days come close to the gym-day goal.
        for day in proposal.days {
            let energy = proposal.after(day)[.energy] ?? 0
            #expect(energy > 2300 && energy < 2500, "\(day.day): \(energy)")
            let protein = proposal.after(day)[.protein] ?? 0
            #expect(protein > 150 && protein < 175, "\(day.day): \(protein)")
        }
        // The chips read like the real chat's.
        let chips = lines.filter { $0.kind == .activity }.flatMap(\.chips).map(\.title)
        #expect(chips == ["Looked at 7 days", "Read your goals and plan", "Searched foods: skyr", "Prepared a preview"])
        // The demo sends no context block and no notes.
        #expect(chat.pendingNotes.isEmpty)
    }

    @Test func theDemoDayWrapsOnlyAfterItsWeekday() {
        // Never inside the day ("Dec" / "26"), but after the weekday's comma: the whole date kept
        // together left "Here's a plan for" alone on the first line at large text.
        #expect(AIAssistant.dayKeptTogether("Sat, Dec 26") == "Sat, Dec\u{00A0}26")
        #expect(AIAssistant.dayKeptTogether("Sa., 26. Dez.") == "Sa., 26.\u{00A0}Dez.")
        // Without a comma it all stays together.
        #expect(AIAssistant.dayKeptTogether("Sat 26 Dec") == "Sat\u{00A0}26\u{00A0}Dec")
        #expect(AIAssistant.dayKeptTogether("Sat,") == "Sat,")
        let name = AIAssistant.demoDayName(AITestData.tomorrow, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(name.filter { $0 == " " }.count == 1, "\(name)")
        #expect(name.contains(", "), "\(name)")
    }
}
