import Foundation
import BinisoftKitCore

// Round 10 (photo logging): Nina looks at a meal photo. ONE request with no tools, like typed quick
// log (`AIQuickLog`): the photo first (`AIPhotoPrep`: at most 1568 px on the long edge, JPEG, no
// metadata), then the same <context> as quick log (the target day and meal, how the camera was
// opened), the person's own foods, saved meals and usual foods of that meal as <candidates>, and
// what they wrote with the photo. The answer is AIQuickLog's proposal JSON (or not_food), read and
// checked by AIQuickLog's parser and checks plus the photo's own: every new food is a ✦ estimate,
// the target meal unless the person's words name another, at most 12 entries, no water. The app
// shows it as an editable review before anything is added (package A's `LogReview`).
//
// Rules: `system` is byte-stable (no dates, no data, no model names; fixture
// Tests/NinaCoreTests/Fixtures/ai-photo-system.txt); the photo goes only with the person's tap and
// the consent; logs never name foods or hold photo data.

/// Nina's meal photo request: its fixed parts, the request, reading the answer.
public enum AIPhotoLog {
    // MARK: Limits

    /// Judging portions from a picture needs a little more thought than typed text.
    public static let effort: AIEffort = .medium
    /// One JSON object for a plate of food. Build 85: 6,000 (was 4,000) – new foods carry their
    /// vitamins and minerals too.
    public static let maxTokens = 6_000
    /// After this the row says "Still working…" (the photo has to travel first).
    public static let softLimit: Duration = .seconds(15)
    /// After this the request is cancelled ("Nina took too long").
    public static let giveUpAfter: Duration = .seconds(45)
    /// The person's foods offered as candidates, in all.
    public static let candidateLimit = 24
    /// Most entries one photo may add (the rest become notes).
    public static let maxEntries = 12
    /// Bump with any change of `systemText` (and the fixture with it). 3 (Build 85): new foods carry
    /// the tracked vitamins and minerals too.
    public static let version = 3
    /// The <candidates> block's line: there is no typed line to match, only the photo.
    public static let candidatesLine = "the photo"

    // MARK: The system prompt

    /// One block, byte-stable: it embeds propose_changes' schema (deterministic JSON).
    public static let system: [String] = [systemText]

    static let systemText: String = template.replacingOccurrences(of: schemaSlot, with: AIAssistant.proposalSchema.jsonString)

    /// Where the schema goes in `template` (the fixture keeps the slot, so a change of the
    /// proposal schema doesn't change the fixture).
    static let schemaSlot = "{{schema}}"

    static let template = """
    You log meals for Nina, a nutrition diary, from one photo the person took of what they eat or drink. Answer \
    with exactly one JSON object and nothing else – no markdown, no code fences, no words around it. The object \
    has the shape of this JSON Schema: {{schema}}. When the photo shows no food or drink, answer \
    {"not_food": true, "note": "<one short sentence on what the photo shows>"}.

    Rules: Every food or drink you can see becomes one entry: parts of a plate that lie apart are separate \
    entries (a schnitzel and its potato salad), a mixed dish is one (a stew, a salad, a sandwich, a pizza). Log \
    one person's portion: for a pot, a platter or several plates, log one plate's worth and say so in the note. \
    Log only what you can see or what the dish is clearly made of; guess nothing hidden. <candidates> lists the \
    person's own foods, saved meals and what they often eat at this meal: when one is the same food (same kind; \
    brand and preparation fit), use its id. Only when none fits, add the food to foods: a short key, the name in \
    the food-name language from <context> with name_de, its category when one fits, typical values per 100 g \
    or 100 ml as prepared, from food tables (energy, protein, carbs and fat, and always fiber, sugar, saturated \
    fat, sodium, potassium, calcium, iron, magnesium, zinc, vitamins C, D, E, B12 and folate – 0 where the food \
    has none; cooking fat and sauce in the dish's values), estimate true, and one natural portion in servings; then log it by its key. Amounts: your best estimate of \
    what is in the photo, in g (ml for drinks) – judge the size by the plate, the cutlery, a hand or the \
    packaging; a candidate's portion name ("slice", "piece") only for whole ones you can count. A package with a \
    readable brand: name the brand. Day and meal: the target in <context>, unless <text> names another; meal is \
    a slot id from <context>; status as the target. At most 12 entries. Water and meals stay empty. <text> is \
    what the person wrote with the photo ("only half", "with oat milk"), empty when they wrote nothing – follow \
    it. note: one short line on what you see and how much ("A plate of spaghetti bolognese, about 400 g, with \
    parmesan."), in plain words and without any judgement about the food.
    """

    // MARK: The request

    /// Everything one photo request is written from (the photo aside).
    public struct Facts: Equatable, Sendable {
        /// `AIPromptContext.now()`.
        public var now: String
        public var today: DayKey
        public var dayStartHour: Int
        /// `LogTarget.reasonText`.
        public var targetLine: String
        /// `LogEntryPoint.photo(day:meal:).spoken`.
        public var cameFrom: String
        public var meals: [MealSlot]
        public var language: FoodLanguage
        /// The person's foods in search_foods' shape (`AIAssistant.candidateJSON` of `candidates(…)`).
        public var candidates: [AIJSON]
        /// Food id → name, for the names that fill in while the answer streams.
        public var candidateNames: [String: String]
        /// What the person wrote with the photo ("" when nothing).
        public var words: String

        public init(now: String, today: DayKey, dayStartHour: Int = 0, targetLine: String, cameFrom: String,
                    meals: [MealSlot], language: FoodLanguage = .english, candidates: [AIJSON] = [],
                    candidateNames: [String: String] = [:], words: String = "") {
            self.now = now
            self.today = today
            self.dayStartHour = dayStartHour
            self.targetLine = targetLine
            self.cameFrom = cameFrom
            self.meals = meals
            self.language = language
            self.candidates = candidates
            self.candidateNames = candidateNames
            self.words = words
        }

        /// The candidates as quick log's sets (for `AIQuickLog.streamedNames`).
        public var candidateSets: [AIQuickLog.CandidateSet] {
            candidates.isEmpty ? [] : [AIQuickLog.CandidateSet(line: AIPhotoLog.candidatesLine, json: candidates,
                                                               names: candidateNames)]
        }

        /// The facts as quick log writes them: the same <context>, one <candidates> block, <text>.
        var quickLogFacts: AIQuickLog.Facts {
            AIQuickLog.Facts(now: now, today: today, dayStartHour: dayStartHour, targetLine: targetLine, cameFrom: cameFrom,
                             meals: meals, language: language, candidates: candidateSets,
                             text: words.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// The request's text: quick log's <context>, <candidates> (when any) and <text>.
    public static func request(_ facts: Facts, calendar: Calendar = .current) -> String {
        AIQuickLog.request(facts.quickLogFacts, calendar: calendar)
    }

    /// The one message: the photo, then the text (Anthropic's advice: the image before the words).
    public static func blocks(_ facts: Facts, photo: AIPhotoPrep.Photo, calendar: Calendar = .current) -> [AIJSON] {
        [AIBlock.image(base64: photo.base64, mediaType: photo.mediaType), AIBlock.text(request(facts, calendar: calendar))]
    }

    /// The person's foods to offer: the usual foods of this meal first, then saved meals, then own
    /// foods – at most 12, 6 and the rest of `limit` of each, filled up from the others when one
    /// list is short; each food once.
    public static func candidates(recent: [AIAssistant.FoodMatch], savedMeals: [AIAssistant.FoodMatch],
                                  own: [AIAssistant.FoodMatch], limit: Int = candidateLimit) -> [AIAssistant.FoodMatch] {
        guard limit > 0 else { return [] }
        var seen = Set<String>()
        var chosen: [AIAssistant.FoodMatch] = []
        func take(_ list: [AIAssistant.FoodMatch], upTo quota: Int) {
            var taken = 0
            for match in list where chosen.count < limit && taken < quota {
                if seen.insert(match.record.ref.rawValue).inserted {
                    chosen.append(match)
                    taken += 1
                }
            }
        }
        take(recent, upTo: limit / 2)
        take(savedMeals, upTo: limit / 4)
        take(own, upTo: limit)
        for list in [recent, savedMeals, own] { take(list, upTo: limit) }
        return chosen
    }

    /// For the App Log: counts only – never a food's name or the photo.
    public static func logLine(candidates: Int, photoBytes: Int, hasWords: Bool) -> String {
        "Ask Nina: photo log (\(candidates) candidates, \(max(0, photoBytes) / 1024) KB\(hasWords ? ", with words" : ""))"
    }

    // MARK: Reading the answer

    public enum Read: Equatable, Sendable {
        /// Checked: what Nina suggests, and what was left out.
        case proposal(AIAssistant.ProposalInput, notes: [String])
        /// No food in the photo: Nina's one sentence.
        case notFood(String)
        /// Not one JSON object in the proposal's shape: why, in plain words.
        case invalid(String)
    }

    /// The answer read by `AIQuickLog.parse` and checked by `AIQuickLog.checked`, plus the photo's
    /// rules: no water (left out, said), at most 12 entries, every new food a ✦ estimate, only new
    /// foods an entry logs (one left over isn't saved on its own), and – when the person wrote
    /// nothing – every entry on the target day and meal with the target's status.
    public static func read(_ answer: String, targetDay: DayKey, targetMeal: String, status: EntryStatus,
                            hasWords: Bool) -> Read {
        switch AIQuickLog.parse(answer) {
        case .invalid(let reason):
            return .invalid(reason)
        case .notFood(let note):
            return .notFood(note)
        case .proposal(var input):
            var notes: [String] = []
            if !input.water.isEmpty {
                input.water = []
                notes.append("Water from the photo was left out – add it with the water button.")
            }
            for index in input.foods.indices { input.foods[index].isEstimate = true }
            if !hasWords {
                for index in input.entries.indices {
                    input.entries[index].day = targetDay.rawValue
                    input.entries[index].meal = targetMeal
                    input.entries[index].status = status
                }
            }
            if input.entries.count > maxEntries {
                notes.append("Only the first \(maxEntries) foods from the photo are kept – \(input.entries.count - maxEntries) more left out.")
                input.entries = Array(input.entries.prefix(maxEntries))
            }
            var checked = AIQuickLog.checked(input, found: [], targetDay: targetDay, targetMeal: targetMeal, status: status)
            let logged = Set(checked.input.entries.map { AIProposal.newKey($0.item.food) ?? $0.item.food })
            checked.input.foods.removeAll { !logged.contains($0.key) }
            return .proposal(checked.input, notes: notes + checked.notes)
        }
    }

    /// Nina's "no food" as the camera's card says it.
    public static func notFoodText(_ note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Nina found no food in this photo" : "Nina found no food in this photo – \(trimmed)"
    }

    // MARK: The demo

    /// The screenshots' answer (made-up values; never sent): grilled salmon, rice and broccoli.
    public static func demoAnswer(day: DayKey, meal: String) -> String {
        let dayText = AIJSON.string(day.rawValue).jsonString
        let mealText = AIJSON.string(meal).jsonString
        let foods = [
            #"{"key":"f1","name":"Grilled salmon","name_de":"Lachs, gegrillt","category":"fish","per_100":{"energy_kcal":200,"protein_g":22,"carbs_g":0,"fat_g":12},"servings":[{"name":"fillet","amount":140}],"estimate":true}"#,
            #"{"key":"f2","name":"Rice, cooked","name_de":"Reis, gekocht","category":"grains","per_100":{"energy_kcal":130,"protein_g":2.7,"carbs_g":28,"fat_g":0.3,"fiber_g":0.4},"servings":[{"name":"portion","amount":180}],"estimate":true}"#,
            #"{"key":"f3","name":"Broccoli, steamed","name_de":"Brokkoli, gedünstet","category":"vegetables","per_100":{"energy_kcal":35,"protein_g":2.4,"carbs_g":7,"fat_g":0.4,"fiber_g":3.3},"servings":[{"name":"portion","amount":120}],"estimate":true}"#,
        ]
        let entries = [
            #"{"day":\#(dayText),"meal":\#(mealText),"food":"f1","amount":140,"unit":"g"}"#,
            #"{"day":\#(dayText),"meal":\#(mealText),"food":"f2","amount":180,"unit":"g"}"#,
            #"{"day":\#(dayText),"meal":\#(mealText),"food":"f3","amount":120,"unit":"g"}"#,
        ]
        return #"{"note":"I see grilled salmon with rice and broccoli – about 440 g in all.","foods":["#
            + foods.joined(separator: ",") + #"],"entries":["# + entries.joined(separator: ",") + "]}"
    }

    /// The screenshots' answer for a photo without food.
    public static let demoNotFood = #"{"not_food": true, "note": "I see a keyboard and a desk lamp, but nothing to eat or drink."}"#
}
