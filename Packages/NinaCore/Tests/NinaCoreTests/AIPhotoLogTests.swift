import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

/// Round 10: Nina's meal photo request – the byte-stable system prompt (fixture), the request with
/// the photo first, the person's foods as candidates, reading and checking the answer, the demo,
/// and getting the photo ready (size, quality, no metadata). Foods and numbers are made up.
@Suite("Nina photo log")
struct AIPhotoLogTests {
    let calendar = AITestData.calendar
    let today = DayKey(year: 2026, month: 12, day: 23)

    // MARK: The system prompt

    @Test func theSystemPromptMatchesItsFixture() throws {
        let url = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let fixture = try String(contentsOf: url.appendingPathComponent("ai-photo-system.txt"), encoding: .utf8)
        #expect(AIPhotoLog.template == fixture, "Bump AIPhotoLog.version and update Fixtures/ai-photo-system.txt with the prompt")
        #expect(AIPhotoLog.version == 2)
        #expect(AIPhotoLog.system == [AIPhotoLog.systemText])
        #expect(AIPhotoLog.systemText == fixture.replacingOccurrences(of: "{{schema}}", with: AIAssistant.proposalSchema.jsonString))
        #expect(!AIPhotoLog.systemText.contains("{{schema}}"))
    }

    @Test func theSystemPromptStaysFixed() {
        let text = AIPhotoLog.systemText
        #expect(text.contains("Answer with exactly one JSON object"))
        #expect(text.contains("{\"not_food\": true"))
        #expect(text.contains("estimate true"))
        #expect(text.contains("in g (ml for drinks)"))
        #expect(text.contains("one plate's worth"))
        #expect(text.contains("At most 12 entries"))
        #expect(text.contains("without any judgement about the food"))
        // Version 2: a new food's category, as quick log asks for it.
        #expect(text.contains("with name_de, its category when one fits, typical values"))
        // Nothing that changes with the day, and no model names.
        #expect(text.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) == nil)
        let lower = text.lowercased()
        for name in ["claude", "opus", "sonnet", "haiku"] { #expect(!lower.contains(name), "\(name)") }
        // Its own prompt, not quick log's.
        #expect(AIPhotoLog.systemText != AIQuickLog.systemText)
        #expect(AIPhotoLog.effort == .medium)
        #expect(AIPhotoLog.maxTokens == 4_000)
        #expect(AIPhotoLog.softLimit == .seconds(15))
        #expect(AIPhotoLog.giveUpAfter == .seconds(45))
        #expect(AIPhotoLog.maxEntries == 12)
        #expect(AIPhotoLog.candidateLimit == 24)
    }

    // MARK: The request

    static let porridge = FoodRecord(ref: FoodRef("food:3F2A"), name: "My porridge", nameDE: "Mein Porridge", category: .cereals,
                                     nutrients: NutrientValues([.energy: 120, .protein: 5, .carbs: 18, .fat: 3]),
                                     servings: [Serving(en: "bowl", de: "Schüssel", amount: 300)], source: .custom)

    func facts(words: String = "", candidates: [AIAssistant.FoodMatch] = []) -> AIPhotoLog.Facts {
        let entry = LogEntryPoint.photo(day: today, meal: "breakfast")
        let target = LogTarget.base(entry, today: today, nowMinutes: 8 * 60, meals: MealSlot.defaults,
                                    dayMeals: { _ in ([], []) }, calendar: calendar)
        return AIPhotoLog.Facts(
            now: "Today is Wednesday, 23 December 2026, 08:05 (Europe/Vienna, UTC+01:00).", today: today, dayStartHour: 4,
            targetLine: target.reasonText(status: .eaten, reading: nil, meals: MealSlot.defaults, today: today, calendar: calendar),
            cameFrom: entry.spoken(today: today, calendar: calendar), meals: MealSlot.defaults, language: .german,
            candidates: AIAssistant.candidateJSON(candidates, language: .german),
            candidateNames: Dictionary(uniqueKeysWithValues: candidates.map { ($0.record.ref.rawValue, $0.record.displayName(.german)) }),
            words: words)
    }

    @Test func theRequestIsQuickLogsContextWithTheFoods() {
        let request = AIPhotoLog.request(facts(words: " nur die Hälfte ", candidates: [.init(record: Self.porridge, kind: .own)]),
                                         calendar: calendar)
        #expect(request.hasPrefix("<context>\nToday is Wednesday, 23 December 2026"))
        #expect(request.contains("\nTarget: 2026-12-23 (Wednesday, today) · meal breakfast (Breakfast, usual 07:30) · eaten. Chosen from: the day on screen and the Breakfast card.\n"))
        #expect(request.contains("\nCame in: a photo from the food camera for the breakfast meal, showing today\n"))
        #expect(request.contains("\nFood names: German. Energy unit: kcal.\n</context>\n"))
        #expect(request.contains("<candidates line=\"the photo\">\n[{\"id\":\"food:3F2A\""))
        #expect(request.contains("\"kind\":\"own\""))
        #expect(!request.contains("<found>"))
        #expect(request.hasSuffix("<text>\nnur die Hälfte\n</text>"))
        // Only the photo: no candidates block, an empty <text>.
        let bare = AIPhotoLog.request(facts(), calendar: calendar)
        #expect(!bare.contains("<candidates"))
        #expect(bare.hasSuffix("<text>\n\n</text>"))
    }

    @Test func thePhotoComesFirst() throws {
        let photo = AIPhotoPrep.Photo(data: Data([0xFF, 0xD8, 0xFF, 0xD9]), width: 1265, height: 948)
        let blocks = AIPhotoLog.blocks(facts(), photo: photo, calendar: calendar)
        #expect(blocks.count == 2)
        #expect(blocks[0]["type"]?.stringValue == "image")
        #expect(blocks[0]["source"]?["media_type"]?.stringValue == "image/jpeg")
        #expect(blocks[0]["source"]?["data"]?.stringValue == "/9j/2Q==")
        #expect(blocks[1]["type"]?.stringValue == "text")
        #expect(blocks[1]["text"]?.stringValue == AIPhotoLog.request(facts(), calendar: calendar))
        #expect(photo.base64 == "/9j/2Q==")
    }

    @Test func theNamesStreamFromTheCandidates() {
        let facts = facts(candidates: [.init(record: Self.porridge, kind: .own)])
        #expect(facts.candidateSets.count == 1)
        let partial = #"{"note":"","entries":[{"day":"2026-12-23","meal":"breakfast","food":"food:3F2A","amount":300,"unit":"g"},{"#
        #expect(AIQuickLog.streamedNames(partial, candidates: facts.candidateSets) == ["Mein Porridge"])
        #expect(self.facts().candidateSets.isEmpty)
    }

    // MARK: The person's foods

    func match(_ id: String, _ kind: AIAssistant.FoodKind = .own) -> AIAssistant.FoodMatch {
        AIAssistant.FoodMatch(record: FoodRecord(ref: FoodRef(id), name: id, nutrients: NutrientValues([.energy: 100]),
                                                 source: kind == .builtIn ? .catalog : .custom), kind: kind)
    }

    @Test func candidatesMixTheUsualFoodsSavedMealsAndOwnFoods() {
        let recent = (1...20).map { match("usda:\($0)", .builtIn) }
        let meals = (1...10).map { match("recipe:m\($0)", .meal) }
        let own = (1...30).map { match("food:\($0)") }
        let chosen = AIPhotoLog.candidates(recent: recent, savedMeals: meals, own: own)
        #expect(chosen.count == 24)
        #expect(chosen.filter { $0.kind == .builtIn }.count == 12)
        #expect(chosen.filter { $0.kind == .meal }.count == 6)
        #expect(chosen.filter { $0.kind == .own }.count == 6)
        #expect(chosen.first?.record.ref.rawValue == "usda:1")
        // A short list leaves room for the others; each food once.
        let few = AIPhotoLog.candidates(recent: [match("food:1"), match("food:1")], savedMeals: [], own: (1...30).map { match("food:\($0)") })
        #expect(few.count == 24)
        #expect(Set(few.map(\.record.ref.rawValue)).count == 24)
        #expect(few.first?.record.ref.rawValue == "food:1")
        #expect(AIPhotoLog.candidates(recent: recent, savedMeals: [], own: [], limit: 0).isEmpty)
        #expect(AIPhotoLog.candidates(recent: [], savedMeals: [], own: []).isEmpty)
    }

    // MARK: Reading the answer

    static let answer = #"{"note":"A bowl of porridge with berries, about 350 g.","foods":[{"key":"f1","name":"Berries","name_de":"Beeren","per_100":{"energy_kcal":45,"protein_g":0.8,"carbs_g":9,"fat_g":0.3},"estimate":false}],"entries":[{"day":"2026-12-20","meal":"dinner","food":"food:3F2A","amount":300,"unit":"g"},{"day":"2026-12-23","meal":"breakfast","food":"f1","amount":50,"unit":"g"}],"water":[{"day":"2026-12-23","ml":250}]}"#

    @Test func theAnswerIsCheckedForAPhoto() throws {
        guard case .proposal(let input, let notes) = AIPhotoLog.read(Self.answer, targetDay: today, targetMeal: "breakfast",
                                                                    status: .eaten, hasWords: false) else {
            Issue.record("proposal")
            return
        }
        // Every new food is an estimate, even one Nina called exact.
        #expect(input.foods.map(\.isEstimate) == [true])
        // Without words: the target day and meal for everything.
        #expect(input.entries.map(\.day) == [today.rawValue, today.rawValue])
        #expect(input.entries.map(\.meal) == ["breakfast", "breakfast"])
        #expect(input.entries.map(\.status) == [.eaten, .eaten])
        // No water from a photo.
        #expect(input.water.isEmpty)
        #expect(notes == ["Water from the photo was left out – add it with the water button."])
        #expect(input.note == "A bowl of porridge with berries, about 350 g.")
    }

    @Test func wordsMayNameAnotherMeal() throws {
        guard case .proposal(let input, _) = AIPhotoLog.read(Self.answer, targetDay: today, targetMeal: "breakfast",
                                                            status: .eaten, hasWords: true) else {
            Issue.record("proposal")
            return
        }
        #expect(input.entries.map(\.meal) == ["dinner", "breakfast"])
        #expect(input.entries.map(\.day) == ["2026-12-20", today.rawValue])
        // The target's status only on the target day.
        #expect(input.entries.map(\.status) == [nil, .eaten])
    }

    @Test func onlyFoodsAnEntryLogsAndTheTargetsStatus() throws {
        // f2 is never logged, f3's entry is past the 12: neither is saved as an own food on its own.
        // Without words Nina's "planned" for today's breakfast becomes the target's status.
        let entries = (1...11).map { #"{"day":"2026-12-23","meal":"breakfast","food":"usda:\#($0)","amount":100,"unit":"g"}"# }
            + [#"{"day":"2026-12-23","meal":"breakfast","food":"f1","amount":50,"unit":"g","status":"planned"}"#,
               #"{"day":"2026-12-23","meal":"breakfast","food":"new:f3","amount":20,"unit":"g"}"#]
        let food = { (key: String) in
            #"{"key":"\#(key)","name":"Food \#(key)","name_de":"Essen \#(key)","per_100":{"energy_kcal":100,"protein_g":1,"carbs_g":20,"fat_g":1},"estimate":true}"#
        }
        let answer = #"{"note":"A breakfast table.","foods":["# + ["f1", "f2", "f3"].map(food).joined(separator: ",")
            + #"],"entries":["# + entries.joined(separator: ",") + "]}"
        guard case .proposal(let input, let notes) = AIPhotoLog.read(answer, targetDay: today, targetMeal: "breakfast",
                                                                    status: .eaten, hasWords: false) else {
            Issue.record("proposal")
            return
        }
        #expect(input.entries.count == 12)
        #expect(input.foods.map(\.key) == ["f1"])
        #expect(input.entries.allSatisfy { $0.status == .eaten })
        #expect(notes == ["Only the first 12 foods from the photo are kept – 1 more left out."])
        // With words Nina's status stays.
        guard case .proposal(let worded, _) = AIPhotoLog.read(answer, targetDay: today, targetMeal: "breakfast",
                                                             status: .eaten, hasWords: true) else {
            Issue.record("worded")
            return
        }
        #expect(worded.entries[11].status == .planned)
    }

    @Test func tooManyFoodsAndOtherAnswers() {
        let entries = (1...15).map { #"{"day":"2026-12-23","meal":"lunch","food":"usda:\#($0)","amount":100,"unit":"g"}"# }
        let many = #"{"note":"A buffet.","entries":["# + entries.joined(separator: ",") + "]}"
        guard case .proposal(let input, let notes) = AIPhotoLog.read(many, targetDay: today, targetMeal: "lunch", status: .eaten,
                                                                    hasWords: false) else {
            Issue.record("proposal")
            return
        }
        #expect(input.entries.count == 12)
        #expect(notes == ["Only the first 12 foods from the photo are kept – 3 more left out."])
        #expect(AIPhotoLog.read(AIPhotoLog.demoNotFood, targetDay: today, targetMeal: "lunch", status: .eaten, hasWords: false)
                == .notFood("I see a keyboard and a desk lamp, but nothing to eat or drink."))
        if case .invalid(let reason) = AIPhotoLog.read("I can't see well.", targetDay: today, targetMeal: "lunch", status: .eaten,
                                                       hasWords: false) {
            #expect(!reason.isEmpty)
        } else {
            Issue.record("invalid")
        }
        #expect(AIPhotoLog.notFoodText("") == "Nina found no food in this photo")
        #expect(AIPhotoLog.notFoodText(" I see a cat. ") == "Nina found no food in this photo – I see a cat.")
    }

    @Test func logsNeverNameFoods() {
        #expect(AIPhotoLog.logLine(candidates: 12, photoBytes: 420_000, hasWords: true)
                == "Ask Nina: photo log (12 candidates, 410 KB, with words)")
        #expect(AIPhotoLog.logLine(candidates: 0, photoBytes: -1, hasWords: false) == "Ask Nina: photo log (0 candidates, 0 KB)")
    }

    // MARK: The demo

    @Test func theDemoAnswerPassesThePreview() throws {
        let answer = AIPhotoLog.demoAnswer(day: today, meal: "lunch")
        guard case .proposal(let input, let notes) = AIPhotoLog.read(answer, targetDay: today, targetMeal: "lunch", status: .eaten,
                                                                    hasWords: false) else {
            Issue.record("demo")
            return
        }
        #expect(notes.isEmpty)
        #expect(input.foods.map(\.nameDE) == ["Lachs, gegrillt", "Reis, gekocht", "Brokkoli, gedünstet"])
        #expect(input.foods.map(\.category) == [.fish, .grains, .vegetables])
        #expect(input.entries.map(\.item.amount) == [140, 180, 120])
        #expect(input.note.hasPrefix("I see grilled salmon"))
        var world = AITestData.world()
        world.today = today
        world.days = [today: AIAssistant.ProposalWorld.Day(goals: AITestData.goals)]
        let outcome = AIAssistant.preview(input, id: "photo-demo", world: world, calendar: calendar, repeats: .allowed)
        let proposal = try #require(outcome.proposal)
        #expect(proposal.foods.count == 3)
        #expect(proposal.foods.allSatisfy { $0.isEstimate })
        let items = proposal.days.flatMap(\.groups).flatMap(\.items)
        #expect(items.count == 3)
        // 280 + 234 + 42 kcal.
        #expect(abs(items.reduce(0) { $0 + $1.nutrients.energy } - 556) < 1)
    }

    // MARK: Getting the photo ready

    @Test func sizes() {
        // A 12 MP photo: about 1.2 MP, the aspect kept.
        let large = AIPhotoPrep.size(width: 4032, height: 3024)
        #expect(large.width <= AIPhotoPrep.maxLongEdge && large.height <= AIPhotoPrep.maxLongEdge)
        #expect(large.width * large.height <= AIPhotoPrep.maxPixels)
        #expect(large.width * large.height > 1_150_000)
        #expect(abs(Double(large.width) / Double(large.height) - 4.0 / 3.0) < 0.01)
        // A long panorama: the long edge decides.
        let wide = AIPhotoPrep.size(width: 8000, height: 2000)
        #expect(wide.width == 1568)
        #expect(wide.height == 392)
        // Never larger than the photo.
        #expect(AIPhotoPrep.size(width: 800, height: 600) == (800, 600))
        #expect(AIPhotoPrep.size(width: 0, height: 600) == (0, 0))
    }

    @Test func qualityThenSize() {
        let first = AIPhotoPrep.firstAttempt(width: 4032, height: 3024)
        #expect(first.quality == 0.8)
        #expect(AIPhotoPrep.next(after: first, bytes: 900_000) == .send)
        #expect(AIPhotoPrep.next(after: first, bytes: 2_000_000)
                == .retry(AIPhotoPrep.Attempt(width: first.width, height: first.height, quality: 0.7)))
        let lowest = AIPhotoPrep.Attempt(width: first.width, height: first.height, quality: 0.5)
        guard case .retry(let smaller) = AIPhotoPrep.next(after: lowest, bytes: 2_000_000) else {
            Issue.record("smaller")
            return
        }
        #expect(smaller.quality == 0.8)
        #expect(smaller.width == Int(Double(first.width) * 0.8))
        #expect(AIPhotoPrep.next(after: AIPhotoPrep.Attempt(width: 600, height: 450, quality: 0.5), bytes: 2_000_000) == .tooLarge)
    }

    /// A tiny JPEG's segments: what the camera writes around the picture.
    static func jpeg(trailer: [UInt8] = []) -> Data {
        func segment(_ marker: UInt8, _ payload: [UInt8]) -> [UInt8] {
            let length = payload.count + 2
            return [0xFF, marker, UInt8(length >> 8), UInt8(length & 0xFF)] + payload
        }
        var bytes: [UInt8] = [0xFF, 0xD8]
        bytes += segment(0xE0, Array("JFIF\0".utf8) + [1, 1, 0, 0, 1, 0, 1, 0, 0])
        bytes += segment(0xE1, Array("Exif\0\0GPS 48.2N 16.4E 2026:12:23".utf8))
        bytes += segment(0xE1, Array("http://ns.adobe.com/xap/1.0/\0<x:xmpmeta/>".utf8))
        bytes += segment(0xE2, Array("ICC_PROFILE\0".utf8) + [1, 1, 42, 42])
        bytes += segment(0xE2, Array("MPF\0".utf8) + [0, 0, 1, 2])
        bytes += segment(0xEB, Array("HDR gain map".utf8))
        bytes += segment(0xFE, Array("A comment".utf8))
        bytes += segment(0xDB, [0x00] + Array(repeating: 1, count: 64))
        bytes += segment(0xC0, [8, 0, 2, 0, 2, 1, 1, 0x11, 0])
        bytes += segment(0xEE, Array("Adobe".utf8) + [0, 100, 0, 0, 0, 0, 1])
        bytes += segment(0xDA, [1, 1, 0, 0, 63, 0])
        // Scan data with a stuffed 0xFF and a restart marker.
        bytes += [0x12, 0xFF, 0x00, 0x34, 0xFF, 0xD0, 0x56]
        bytes += [0xFF, 0xD9]
        return Data(bytes + trailer)
    }

    @Test func noMetadataLeavesThePhone() throws {
        let original = Self.jpeg(trailer: [0xFF, 0xD8, 0xFF, 0xE1, 0, 4, 1, 2, 0xFF, 0xD9])
        #expect(AIPhotoPrep.hasMetadata(original))
        let stripped = try #require(AIPhotoPrep.strippingMetadata(original))
        let text = String(decoding: stripped, as: UTF8.self)
        for gone in ["Exif", "GPS", "xmpmeta", "MPF", "gain map", "A comment"] {
            #expect(!text.contains(gone), "\(gone)")
        }
        for kept in ["JFIF", "ICC_PROFILE", "Adobe"] {
            #expect(text.contains(kept), "\(kept)")
        }
        let bytes = [UInt8](stripped)
        #expect(Array(bytes.prefix(2)) == [0xFF, 0xD8])
        #expect(Array(bytes.suffix(9)) == [0x12, 0xFF, 0x00, 0x34, 0xFF, 0xD0, 0x56, 0xFF, 0xD9])
        // Already clean: the same bytes; stripping twice changes nothing.
        #expect(!AIPhotoPrep.hasMetadata(stripped))
        #expect(AIPhotoPrep.strippingMetadata(stripped) == stripped)
        // Not a JPEG, or cut off.
        #expect(AIPhotoPrep.strippingMetadata(Data("not a picture".utf8)) == nil)
        #expect(AIPhotoPrep.strippingMetadata(Data([0xFF, 0xD8, 0xFF, 0xE1, 0x10])) == nil)
        #expect(!AIPhotoPrep.hasMetadata(Data([1, 2, 3])))
    }

    @Test func noThumbnailLeavesThePhoneEither() throws {
        // JFIF with a 2 × 1 thumbnail (6 bytes of pixels), then a JFXX thumbnail segment.
        let jfif: [UInt8] = Array("JFIF\0".utf8) + [1, 2, 0, 0, 1, 0, 1, 2, 1] + [9, 9, 9, 8, 8, 8]
        let jfxx: [UInt8] = Array("JFXX\0".utf8) + [0x13, 7, 7, 7]
        let picture = [UInt8](Self.jpeg()).dropFirst(2 + 2 + 16)
        func segment(_ marker: UInt8, _ payload: [UInt8]) -> [UInt8] {
            [0xFF, marker, UInt8((payload.count + 2) >> 8), UInt8((payload.count + 2) & 0xFF)] + payload
        }
        let original = Data([0xFF, 0xD8] + segment(0xE0, jfif) + segment(0xE0, jfxx) + picture)
        #expect(AIPhotoPrep.hasMetadata(original))
        let stripped = [UInt8](try #require(AIPhotoPrep.strippingMetadata(original)))
        // The header stays, 16 bytes long, with a thumbnail of 0 × 0.
        let header: [UInt8] = [0xFF, 0xE0, 0, 16] + Array("JFIF\0".utf8) + [1, 2, 0, 0, 1, 0, 1, 0, 0]
        #expect(Array(stripped[2..<20]) == header)
        #expect(!String(decoding: stripped, as: UTF8.self).contains("JFXX"))
        #expect(!stripped.contains(9))
        #expect(AIPhotoPrep.strippingMetadata(Data(stripped)) == Data(stripped))
    }
}
