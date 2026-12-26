import Foundation
import BinisoftKitCore

// The demo's chat (`-DemoScreen aichat`, the tour's practice page): a made-up conversation with
// no network – a question about the week answered with numbers, then a plan for the next two days
// as a preview card. The foods and numbers are invented; the preview is built by the same
// `preview(_:id:world:)` the real chat uses, so it shows what a real one looks like.

extension AIAssistant {
    /// The preview's tool call id in the demo chat.
    public static let demoProposalID = "toolu_demo_plan"

    /// Made-up foods the demo plans with (per 100 g, or per serving for the saved meal).
    static func demoFoods(language: FoodLanguage) -> [FoodRecord] {
        [
            FoodRecord(ref: FoodRef("demo:skyr"), name: "Skyr, plain", nameDE: "Skyr natur", category: .dairy,
                       nutrients: NutrientValues([.energy: 63, .protein: 11, .carbs: 4, .fat: 0.2]),
                       servings: [Serving(en: "cup", de: "Becher", amount: 150)], source: .catalog),
            FoodRecord(ref: FoodRef("demo:oats"), name: "Oats", nameDE: "Haferflocken", category: .cereals,
                       nutrients: NutrientValues([.energy: 379, .protein: 13.2, .carbs: 67.7, .fat: 6.5, .fiber: 10.1]),
                       source: .catalog),
            FoodRecord(ref: FoodRef("demo:blueberries"), name: "Blueberries", nameDE: "Heidelbeeren", category: .fruit,
                       nutrients: NutrientValues([.energy: 57, .protein: 0.7, .carbs: 14.5, .fat: 0.3, .fiber: 2.4]),
                       source: .catalog),
            FoodRecord(ref: FoodRef("demo:almonds"), name: "Almonds", nameDE: "Mandeln", category: .nuts,
                       nutrients: NutrientValues([.energy: 579, .protein: 21.2, .carbs: 21.6, .fat: 49.9, .fiber: 12.5]),
                       source: .catalog),
            FoodRecord(ref: FoodRef("demo:banana"), name: "Banana", nameDE: "Banane", category: .fruit,
                       nutrients: NutrientValues([.energy: 89, .protein: 1.1, .carbs: 22.8, .fat: 0.3, .fiber: 2.6]),
                       source: .catalog),
            FoodRecord(ref: FoodRef("demo:salmon"), name: "Salmon fillet", nameDE: "Lachsfilet", category: .fish,
                       nutrients: NutrientValues([.energy: 208, .protein: 20, .carbs: 0, .fat: 13.4]), source: .catalog),
            FoodRecord(ref: FoodRef("demo:potatoes"), name: "Potatoes, boiled", nameDE: "Erdäpfel, gekocht", category: .vegetables,
                       nutrients: NutrientValues([.energy: 86, .protein: 1.7, .carbs: 20, .fat: 0.1, .fiber: 1.8]), source: .catalog),
            FoodRecord(ref: FoodRef("recipe:0D3E5F70-1A2B-4C3D-8E9F-A0B1C2D3E4F5"), name: "Chicken rice bowl",
                       category: .dishes, unit: .serving,
                       nutrients: NutrientValues([.energy: 640, .protein: 48, .carbs: 72, .fat: 16, .fiber: 6]), source: .recipe),
        ]
    }

    /// The demo's proposal input: breakfast, lunch and dinner for tomorrow and the day after, one
    /// new food (an estimate) and water.
    static func demoProposalInput(today: DayKey, calendar: Calendar) -> AIJSON {
        let first = today.adding(days: 1, calendar: calendar).rawValue
        let second = today.adding(days: 2, calendar: calendar).rawValue
        func entry(_ day: String, _ meal: String, _ food: String, _ amount: Double, _ unit: String) -> AIJSON {
            .object([AIJSON.Member("day", .string(day)), AIJSON.Member("meal", .string(meal)), AIJSON.Member("food", .string(food)),
                     AIJSON.Member("amount", .number(amount)), AIJSON.Member("unit", .string(unit))])
        }
        let shake = AIJSON.object([
            AIJSON.Member("key", .string("shake")), AIJSON.Member("name", .string("Protein shake with milk")),
            AIJSON.Member("unit", .string("ml")),
            AIJSON.Member("per_100", .object([AIJSON.Member("energy_kcal", .number(72)), AIJSON.Member("protein_g", .number(9)),
                                              AIJSON.Member("carbs_g", .number(5)), AIJSON.Member("fat_g", .number(1.6))])),
            AIJSON.Member("servings", .array([.object([AIJSON.Member("name", .string("shaker")), AIJSON.Member("amount", .number(330))])])),
            AIJSON.Member("estimate", .bool(true)),
        ])
        return .object([
            AIJSON.Member("note", .string("Your gym days: about 2,400 kcal and 160 g protein, in three meals and two snacks.")),
            AIJSON.Member("foods", .array([shake])),
            AIJSON.Member("entries", .array([
                entry(first, "breakfast", "demo:oats", 80, "g"),
                entry(first, "breakfast", "demo:skyr", 1, "cup"),
                entry(first, "breakfast", "demo:blueberries", 100, "g"),
                entry(first, "lunch", "recipe:0D3E5F70-1A2B-4C3D-8E9F-A0B1C2D3E4F5", 1, "serving"),
                entry(first, "snack", "new:shake", 1, "shaker"),
                entry(first, "snack", "demo:almonds", 30, "g"),
                entry(first, "snack", "demo:banana", 120, "g"),
                entry(first, "dinner", "demo:salmon", 200, "g"),
                entry(first, "dinner", "demo:potatoes", 400, "g"),
                entry(second, "breakfast", "demo:oats", 80, "g"),
                entry(second, "breakfast", "demo:skyr", 1, "cup"),
                entry(second, "lunch", "recipe:0D3E5F70-1A2B-4C3D-8E9F-A0B1C2D3E4F5", 1, "serving"),
                entry(second, "snack", "new:shake", 1, "shaker"),
                entry(second, "snack", "demo:almonds", 30, "g"),
                entry(second, "snack", "demo:banana", 120, "g"),
                entry(second, "dinner", "demo:salmon", 200, "g"),
                entry(second, "dinner", "demo:potatoes", 450, "g"),
            ])),
            AIJSON.Member("water", .array([.object([AIJSON.Member("day", .string(first)), AIJSON.Member("ml", .number(500))])])),
        ])
    }

    /// The demo chat on `today` (the dates follow the day the demo runs). `goals`: the demo's
    /// goals on those days.
    public static func demoChat(today: DayKey, goals: DailyTargets, meals: [MealSlot] = MealSlot.defaults,
                                language: FoodLanguage = .english, now: Date = Date(), calendar: Calendar = .current) -> AIChat {
        let foods = Dictionary(demoFoods(language: language).map { ($0.ref.rawValue, $0) }, uniquingKeysWith: { first, _ in first })
        var days: [DayKey: ProposalWorld.Day] = [:]
        for offset in 1...2 {
            days[today.adding(days: offset, calendar: calendar)] = ProposalWorld.Day(goals: goals, dayType: "Gym 🏋️")
        }
        let world = ProposalWorld(today: today, meals: meals, language: language, foods: foods, days: days)
        let input = demoProposalInput(today: today, calendar: calendar)
        let outcome = preview(ProposalInput(input), id: demoProposalID, world: world, calendar: calendar)
        let first = today.adding(days: 1, calendar: calendar)

        func call(_ id: String, _ tool: Tool, _ input: AIJSON) -> AIJSON {
            .object([AIJSON.Member("type", .string("tool_use")), AIJSON.Member("id", .string(id)),
                     AIJSON.Member("name", .string(tool.rawValue)), AIJSON.Member("input", input)])
        }
        func thinking(_ text: String) -> AIJSON {
            .object([AIJSON.Member("type", .string("thinking")), AIJSON.Member("thinking", .string(text)),
                     AIJSON.Member("signature", .string("demo"))])
        }
        let weekStart = today.adding(days: -6, calendar: calendar).rawValue

        var chat = AIChat(created: now.addingTimeInterval(-600))
        let messages: [AIMessage] = [
            AIMessage(role: .user, content: [AIBlock.text("How did my week go?")]),
            AIMessage(role: .assistant, content: [
                thinking("Reading the last seven days and the goals of each day type."),
                call("toolu_demo_days", .getDays, .object([AIJSON.Member("from", .string(weekStart)), AIJSON.Member("to", .string(today.rawValue))])),
            ]),
            AIMessage(role: .user, content: [AIBlock.toolResult(id: "toolu_demo_days", .text("{\"days\":[]}"))]),
            AIMessage(role: .assistant, content: [AIBlock.text("""
                A steady week. You logged **6 of 7 days** and averaged **2,280 kcal** – right inside your range \
                (goal 2,250 on rest days, 2,400 on gym days).

                - **Protein:** 148 g a day on average; you reached 160 g on 3 of 4 gym days.
                - **Fiber:** 27 g – a bit under your 32 g. Oats or berries at breakfast close most of that gap.
                - **Water:** 2.1 l a day, goal 2.5 l.

                Your 7-day weight average moved from 81.4 to 81.0 kg, which fits the plan's 0.3–0.5 kg a week.
                """)]),
            AIMessage(role: .user, content: [AIBlock.text("Plan tomorrow and the day after like my plan says")]),
            AIMessage(role: .assistant, content: [
                thinking("Both days are gym days: 2,400 kcal and 160 g protein. Using foods you eat often and your chicken rice bowl at lunch."),
                call("toolu_demo_plan_read", .getProfileAndPlan, .emptyObject),
                call("toolu_demo_search", .searchFoods, .object([AIJSON.Member("query", .string("skyr"))])),
                call(demoProposalID, .proposeChanges, input),
            ]),
            AIMessage(role: .user, content: [
                AIBlock.toolResult(id: "toolu_demo_plan_read", .text("{}")),
                AIBlock.toolResult(id: "toolu_demo_search", .text("{}")),
                AIBlock.toolResult(id: demoProposalID, proposalResult(outcome, calendar: calendar)),
            ]),
            AIMessage(role: .assistant, content: [AIBlock.text("""
                Here's a plan for **\(demoDayName(first, calendar: calendar))** and the day after – both land close to \
                2,400 kcal with about 160 g protein. The shake is new, so its values are an estimate. \
                Untick anything you don't want, then choose **Confirm**.
                """)]),
        ]
        for message in messages { chat.append(message, now: now) }
        if let proposal = outcome.proposal { chat.store(proposal) }
        return chat
    }

    /// The demo answer's day as the preview card above it writes it (the app's `Fmt.weekdayDay`:
    /// "Sat, Dec 26" in English). Not `shortDay` ("Sat 26 Dec"): that is the fixed form for the
    /// AI. Real answers are the AI's own. A wrap may break after the weekday's comma, never inside
    /// the day itself ("Dec 26", "26. Dez."): a whole date kept together left a short first line
    /// at large text ("Here's a plan for" / "Sat, Dec 26 and …").
    static func demoDayName(_ day: DayKey, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        return dayKeptTogether(day.date(calendar: calendar).formatted(style))
    }

    /// "Sat, Dec 26" → "Sat, Dec\u{00A0}26" (German "Sa., 26.\u{00A0}Dez."): every space a no-break
    /// space, then the first one after the first comma a plain space again. Without a comma
    /// ("Sat 26 Dec") all of it stays together. The app's `Fmt.weekdayDay` does the same.
    static func dayKeptTogether(_ text: String) -> String {
        var kept = text.replacingOccurrences(of: " ", with: "\u{00A0}")
        guard let comma = kept.firstIndex(of: ","),
              let space = kept[comma...].firstIndex(of: "\u{00A0}") else { return kept }
        kept.replaceSubrange(space...space, with: " ")
        return kept
    }

    /// Build 85: the demo's memory (Settings → AI → What Nina Remembers in the demo): made-up notes,
    /// added over the last weeks before `now`.
    public static func demoMemory(now: Date) -> AIMemory {
        let day = 24.0 * 3600
        return AIMemory(notes: [
            AIMemory.Note(id: "m1", text: "Wants to lose about 4 kg by summer while keeping protein high.", kind: .goal,
                          added: now.addingTimeInterval(-40 * day)),
            AIMemory.Note(id: "m2", text: "Doesn't like mushrooms; loves berries and Greek yoghurt.", kind: .preference,
                          added: now.addingTimeInterval(-33 * day)),
            AIMemory.Note(id: "m3", text: "Trains Monday, Wednesday and Friday evenings.", kind: .routine,
                          added: now.addingTimeInterval(-21 * day)),
            AIMemory.Note(id: "m4", text: "Wants estimated vitamins and minerals for every food Nina adds or fills in.",
                          kind: .preference, added: now.addingTimeInterval(-2 * day)),
        ])
    }
}
