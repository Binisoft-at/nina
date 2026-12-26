import Foundation

// Round 10, the check-in in the app (package C2): what the app hands the check-in from the diary
// and from Nina's review – the day's facts for the opening line and for the ring, and the short
// readback Nina says before anything is added ("Breakfast: 2 × Egg and Toast. That's 1,980 kcal.
// Shall I add it?"). The diary's numbers are the plan's targets and what was logged – never
// Apple Health's activity bonus.

public enum CallDiary {
    /// One diary entry, as far as a check-in cares.
    public struct Entry: Equatable, Sendable {
        public var meal: String
        public var status: EntryStatus
        public var energy: Double
        public var protein: Double
        /// The food's name as logged (Build 85: "What did I have for lunch?", `CallQuestion`).
        public var name: String

        public init(meal: String, status: EntryStatus = .eaten, energy: Double = 0, protein: Double = 0, name: String = "") {
            self.meal = meal
            self.status = status
            self.energy = energy
            self.protein = protein
            self.name = name
        }
    }

    /// The meals with something eaten or skipped (planned food doesn't count as logged).
    public static func logged(_ entries: [Entry]) -> Set<String> {
        Set(entries.filter { $0.status != .planned }.map(\.meal))
    }

    /// A day for `CallPlan` (the ring): what was logged and eaten, and the plan's kcal target.
    public static func day(_ day: DayKey, entries: [Entry], energyGoal: Double) -> CallPlan.Day {
        let eaten = entries.filter { $0.status == .eaten }.reduce(0) { $0 + $1.energy }
        return CallPlan.Day(day: day, logged: logged(entries), eaten: eaten, goal: max(0, energyGoal))
    }

    /// A day for `CallScript.opening`: the same, with protein.
    public static func facts(_ entries: [Entry], energyGoal: Double, proteinGoal: Double) -> CallScript.DayFacts {
        let eaten = entries.filter { $0.status == .eaten }
        return CallScript.DayFacts(logged: logged(entries), energy: eaten.reduce(0) { $0 + $1.energy },
                                   protein: eaten.reduce(0) { $0 + $1.protein }, energyGoal: max(0, energyGoal),
                                   proteinGoal: max(0, proteinGoal))
    }
}

public enum CallReview {
    /// How a food is read back: the review's name up to its first comma ("Egg, boiled" → "Egg"),
    /// with the count for two or more of a portion ("2 × Egg"); grams and millilitres aren't read.
    public static func spokenName(_ item: LogReview.Item) -> String {
        let full = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let head = full.split(separator: ",", maxSplits: 1).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? full
        let name = head.isEmpty ? full : head
        let amount = item.amount.text
        let quantity = amount.quantity
        guard !amount.isBaseUnit, quantity >= 2, quantity.rounded() == quantity, quantity < 100 else { return name }
        return "\(Int(quantity)) \u{00D7} \(name)"
    }

    /// The readback of a review: its meals by day and in the person's meal order, the foods of
    /// each, the kcal of everything, and what is left of today's target after it.
    public static func readback(_ review: LogReview, today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> CallScript.Readback {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        let order = Dictionary(slots.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var keys: [String] = []
        var grouped: [String: [LogReview.Item]] = [:]
        for item in review.items {
            let key = item.day.rawValue + "|" + item.meal
            if grouped[key] == nil { keys.append(key) }
            grouped[key, default: []].append(item)
        }
        let groups = keys.compactMap { grouped[$0] }.compactMap { items -> (DayKey, String, [LogReview.Item])? in
            guard let first = items.first else { return nil }
            return (first.day, first.meal, items)
        }.sorted { lhs, rhs in
            if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
            return (order[lhs.1] ?? Int.max) < (order[rhs.1] ?? Int.max)
        }
        let mealLines = groups.map { day, meal, items in
            CallScript.Readback.Meal(meal: meal, dayOffset: today.days(to: day, calendar: calendar), items: items.map(spokenName),
                                     energy: items.reduce(0) { $0 + $1.nutrients.energy })
        }
        return CallScript.Readback(meals: mealLines, energy: review.totals.energy, leftAfter: review.left(on: today)?.energy)
    }

    /// The line Nina says.
    public static func line(_ review: LogReview, today: DayKey, meals: [MealSlot], language: CallLanguage,
                            calendar: Calendar = .current) -> CallLine {
        CallScript.readback(readback(review, today: today, meals: meals, calendar: calendar), meals: meals, language: language)
    }
}

extension CallFlow.Origin {
    /// Talk to Nina on the check-in notification opens the app with the ring's link: a link that
    /// arrives this soon after the tap is that one.
    public static let talkWindow: Double = 15

    /// How a check-in link starts: right after Talk to Nina on the notification at once
    /// (`.notification`), otherwise on the Start screen (`.link` – the microphone waits for a tap).
    public static func ofLink(talkTappedAt: Date?, now: Date) -> CallFlow.Origin {
        guard let tapped = talkTappedAt, now >= tapped, now.timeIntervalSince(tapped) < talkWindow else { return .link }
        return .notification
    }
}
