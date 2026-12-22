import Foundation

/// "What is the one next thing for this day?" – one answer for every surface: Today's accessory,
/// the watch's "Up next", the Today widget's next-meal row and the meal reminder's "Log my usual".
/// Plain values in (`Input`), an ordered list out (`items`); `first` is what a surface with room
/// for one thing shows. Nothing here reads the store: `NinaStore.nextUpInput` gathers the input.
///
/// Today, in this order:
/// 1. **Weigh in** while the plan's morning weigh-in is due.
/// 2. **Eaten as planned?** for planned food whose time has come (within `confirmLead`) or that is
///    the meal of the hour – planned beats the usual.
/// 3. **"Gym day?"** while a day-type suggestion waits (a workout was found).
/// 4. In the late evening (`lateEvening`): the daily **checks** still open.
/// 5. The **meal of the hour** (`MealSlot.suggested(atMinutes:in:logged:)`), never one already
///    logged or planned: its usual ("Lunch – your usual") or "Log Lunch". Snacks only around their
///    own time or with a usual – not as the clock's filler at 5:00 or 22:00.
/// 6. Earlier in the day: the open **checks**.
/// 7. **Water** when it is behind the day's pace (`waterBehind`).
///
/// A day still ahead only plans: each meal with nothing there yet, in order ("Plan Lunch – your
/// usual", "Plan Dinner"). A past day only asks about food still planned there.
public enum NextUp {
    /// Planned food counts as due this many minutes before its time.
    public static let confirmLead = 30
    /// The late evening starts at 20:00, or 90 minutes after the last main meal's time if later.
    public static let lateEveningEarliest = 20 * 60
    /// The water pace: none expected before 7:00, all of it by 21:00.
    public static let waterDay = (start: 7 * 60, end: 21 * 60)

    // MARK: Input

    /// Planned food not eaten yet – one per planned meal or food, as the caller groups it.
    public struct Planned: Equatable, Hashable, Sendable {
        /// Opaque: an entry's or a group's id (the app finds the entries again with it).
        public var id: String
        public var meal: String
        /// "Pasta", "Usual breakfast".
        public var name: String
        public var energy: Double
        /// Its planned time on the clock (minutes after midnight, 0…1439).
        public var minutes: Int

        public init(id: String, meal: String, name: String, energy: Double, minutes: Int) {
            self.id = id
            self.meal = meal
            self.name = name
            self.energy = energy
            self.minutes = minutes
        }
    }

    /// The usual of a meal (`MealSuggestions`): a saved meal, or a food at its usual amount.
    public struct Usual: Equatable, Hashable, Sendable {
        /// Opaque: the `FoodRef` raw value ("recipe:<uuid>", "usda:09040") – `NinaLink.log`'s item.
        public var item: String
        public var name: String
        public var emoji: String
        public var energy: Double
        public var isSavedMeal: Bool
        /// A food's usual amount as written ("2 slices", "150 g"); nil for a saved meal.
        public var amount: String?

        public init(item: String, name: String, emoji: String, energy: Double, isSavedMeal: Bool, amount: String? = nil) {
            self.item = item
            self.name = name
            self.emoji = emoji
            self.energy = energy
            self.isSavedMeal = isSavedMeal
            self.amount = amount
        }
    }

    /// Everything the answer depends on, as plain values.
    public struct Input: Equatable, Sendable {
        /// The day asked about and the diary's today.
        public var day: DayKey
        public var today: DayKey
        /// Now on the clock, minutes after midnight (0…1439).
        public var minutes: Int
        /// The hour the diary day starts: 0:30 with a day start of 3 is late on the day before.
        public var dayStartHour: Int
        public var meals: [MealSlot]
        /// Meals with something eaten or skipped on the day (planned food doesn't count).
        public var logged: [String]
        /// Planned food not eaten yet on the day.
        public var planned: [Planned]
        /// Meal id → its usual (none: "Log Lunch").
        public var usual: [String: Usual]
        /// The day type a found workout suggests ("Gym"), while it waits for an answer.
        public var dayTypeSuggestion: String?
        /// The plan's morning weigh-in is due.
        public var weighInDue: Bool
        /// Daily checks still open on the day.
        public var openChecks: Int
        /// Water so far, the day's goal and one glass (ml).
        public var water: Double
        public var waterGoal: Double
        public var waterGlass: Double

        public init(day: DayKey, today: DayKey, minutes: Int, dayStartHour: Int = 0, meals: [MealSlot],
                    logged: [String] = [], planned: [Planned] = [], usual: [String: Usual] = [:],
                    dayTypeSuggestion: String? = nil, weighInDue: Bool = false, openChecks: Int = 0,
                    water: Double = 0, waterGoal: Double = 0, waterGlass: Double = 250) {
            self.day = day
            self.today = today
            self.minutes = minutes
            self.dayStartHour = dayStartHour
            self.meals = meals
            self.logged = logged
            self.planned = planned
            self.usual = usual
            self.dayTypeSuggestion = dayTypeSuggestion
            self.weighInDue = weighInDue
            self.openChecks = openChecks
            self.water = water
            self.waterGoal = waterGoal
            self.waterGlass = waterGlass
        }
    }

    // MARK: Output

    /// What the next thing is; the surface acts on it (or opens `Item.link`).
    public enum Kind: Equatable, Hashable, Sendable {
        /// Planned food (`Planned.id`) at `meal`: one tap eats it.
        case confirmPlanned(id: String, meal: String)
        /// The usual (`Usual.item`) of `meal`: one tap logs it – planned on a day ahead.
        case logUsual(meal: String, item: String)
        /// The log sheet on `meal` (on a day ahead: plans).
        case logMeal(meal: String)
        /// The suggested day type waits for a yes or no.
        case answerDayType
        case weighIn
        /// `count` daily checks still open.
        case tickChecks(count: Int)
        /// A glass of water.
        case water
        /// Nothing to do now.
        case none

        /// "confirmPlanned", "logUsual", … – for files (`TodaySnapshot.Next.kind`).
        public var name: String {
            switch self {
            case .confirmPlanned: "confirmPlanned"
            case .logUsual: "logUsual"
            case .logMeal: "logMeal"
            case .answerDayType: "answerDayType"
            case .weighIn: "weighIn"
            case .tickChecks: "tickChecks"
            case .water: "water"
            case .none: "none"
            }
        }

        /// The meal it is about, if any.
        public var meal: String? {
            switch self {
            case .confirmPlanned(_, let meal), .logUsual(let meal, _), .logMeal(let meal): meal
            default: nil
            }
        }
    }

    /// One next thing: "Lunch – your usual" / "Pasta · 650 kcal", with its symbol and link.
    public struct Item: Equatable, Hashable, Sendable, Identifiable {
        public var kind: Kind
        public var title: String
        public var subtitle: String?
        /// An SF Symbol for the action (iOS, macOS and watchOS).
        public var symbol: String
        /// The meal's or the food's emoji, if it has one ("🥗").
        public var emoji: String?
        /// What a tap opens where the surface can't act itself (a widget, a notification).
        public var link: NinaLink

        public init(kind: Kind, title: String, subtitle: String? = nil, symbol: String, emoji: String? = nil, link: NinaLink) {
            self.kind = kind
            self.title = title
            self.subtitle = subtitle
            self.symbol = symbol
            self.emoji = emoji
            self.link = link
        }

        /// Stable for SwiftUI lists: "confirm:<id>", "usual:lunch", "meal:lunch", "weigh" …
        public var id: String {
            switch kind {
            case .confirmPlanned(let id, _): "confirm:" + id
            case .logUsual(let meal, _): "usual:" + meal
            case .logMeal(let meal): "meal:" + meal
            case .answerDayType: "daytype"
            case .weighIn: "weigh"
            case .tickChecks: "checks"
            case .water: "water"
            case .none: "none"
            }
        }

        /// "Lunch – your usual, Pasta · 650 kcal" for VoiceOver.
        public var spoken: String {
            [title, subtitle].compactMap { $0 }.joined(separator: ", ")
        }
    }

    /// "Nothing to do now" on `day`.
    public static func nothing(on day: DayKey, today: DayKey) -> Item {
        Item(kind: .none, title: "All done for now", symbol: "checkmark.seal", link: .today(day: day == today ? nil : day))
    }

    /// "650 kcal", "1,240 kcal".
    public static func kcal(_ value: Double) -> String {
        DisplayNumber.grouped(value) + " kcal"
    }

    // MARK: The answer

    /// The one next thing (`items(_:)`'s first), or "All done for now".
    public static func first(_ input: Input, energy: (Double) -> String = NextUp.kcal) -> Item {
        items(input, energy: energy).first ?? nothing(on: input.day, today: input.today)
    }

    /// Every next thing for the day, the most pressing first. `energy` writes kcal.
    public static func items(_ input: Input, energy: (Double) -> String = NextUp.kcal) -> [Item] {
        if input.day > input.today { return planning(input, energy: energy) }
        if input.day < input.today { return dueConfirmations(input, all: true, energy: energy) }
        var items: [Item] = []
        if input.weighInDue {
            items.append(Item(kind: .weighIn, title: "Weigh in", subtitle: "Morning weigh-in", symbol: "scalemass",
                              link: .weigh(value: nil, check: false)))
        }
        items += dueConfirmations(input, all: false, energy: energy)
        if let type = input.dayTypeSuggestion?.trimmingCharacters(in: .whitespaces), !type.isEmpty {
            items.append(Item(kind: .answerDayType, title: dayTypeQuestion(type), subtitle: "A workout was found",
                              symbol: "figure.run", link: .today(day: nil)))
        }
        let late = isLateEvening(input)
        let checks = checksItem(input)
        if late, let checks { items.append(checks) }
        if let meal = mealOfTheHour(input, late: late, energy: energy) { items.append(meal) }
        if !late, let checks { items.append(checks) }
        if waterBehind(input) {
            let left = max(0, input.waterGoal - input.water)
            items.append(Item(kind: .water, title: "Add a glass of water",
                              subtitle: "\(DisplayNumber.grouped(left)) ml to go", symbol: "drop.fill",
                              link: .water(ml: nil)))
        }
        return items
    }

    // MARK: Rules

    /// Minutes on the diary day: a time before the day start belongs to its end (0:30 → 24:30).
    static func dayMinutes(_ minutes: Int, dayStartHour: Int) -> Int {
        let clock = ((minutes % 1440) + 1440) % 1440
        return clock < max(0, min(dayStartHour, 12)) * 60 ? clock + 1440 : clock
    }

    /// The late evening: from 20:00, or 90 minutes after the last main meal's time if later.
    public static func isLateEvening(_ input: Input) -> Bool {
        let mains = input.meals.filter { $0.id != MealSlot.snack.id }
        let lastMain = mains.map { dayMinutes($0.minutes, dayStartHour: input.dayStartHour) }.max() ?? 18 * 60 + 30
        let start = max(lateEveningEarliest, lastMain + 90)
        return dayMinutes(input.minutes, dayStartHour: input.dayStartHour) >= start
    }

    /// Water behind the day's pace by at least a glass: the goal spread from 7:00 to 21:00.
    public static func waterBehind(_ input: Input) -> Bool {
        guard input.waterGoal > 0, input.water < input.waterGoal else { return false }
        let now = dayMinutes(input.minutes, dayStartHour: input.dayStartHour)
        let span = Double(waterDay.end - waterDay.start)
        let share = min(1, max(0, Double(now - waterDay.start) / span))
        let expected = input.waterGoal * share
        return input.water + max(input.waterGlass, 1) <= expected
    }

    /// Planned food to ask about: on today what is due (`confirmLead`) or is the meal of the hour;
    /// on a past day (`all`) everything still planned. Earliest first.
    private static func dueConfirmations(_ input: Input, all: Bool, energy: (Double) -> String) -> [Item] {
        let now = dayMinutes(input.minutes, dayStartHour: input.dayStartHour)
        let hour = all ? nil : MealSlot.suggested(atMinutes: input.minutes, in: input.meals, logged: input.logged).id
        let due = input.planned.filter { (planned: Planned) -> Bool in
            all || dayMinutes(planned.minutes, dayStartHour: input.dayStartHour) <= now + confirmLead || planned.meal == hour
        }
        let sorted = due.sorted { (a: Planned, b: Planned) -> Bool in
            let left = dayMinutes(a.minutes, dayStartHour: input.dayStartHour)
            let right = dayMinutes(b.minutes, dayStartHour: input.dayStartHour)
            return left != right ? left < right : a.id < b.id
        }
        let link: NinaLink = .today(day: input.day == input.today ? nil : input.day)
        var seen = Set<String>()
        return sorted.compactMap { (planned: Planned) -> Item? in
            guard seen.insert(planned.id).inserted else { return nil }
            let slot = mealSlot(planned.meal, in: input.meals)
            let parts = [slot?.name, planned.name.isEmpty ? nil : planned.name, energy(planned.energy)].compactMap { $0 }
            return Item(kind: .confirmPlanned(id: planned.id, meal: planned.meal), title: "Eaten as planned?",
                        subtitle: parts.joined(separator: " · "), symbol: "checkmark.circle", emoji: slot?.emoji, link: link)
        }
    }

    /// The meal of the hour on today, unless it is logged or planned already.
    private static func mealOfTheHour(_ input: Input, late: Bool, energy: (Double) -> String) -> Item? {
        let slot = MealSlot.suggested(atMinutes: input.minutes, in: input.meals, logged: input.logged)
        guard !input.logged.contains(slot.id), !input.planned.contains(where: { $0.meal == slot.id }) else { return nil }
        let usual = input.usual[slot.id]
        if slot.id == MealSlot.snack.id, usual == nil {
            // Snacks as the clock's filler (early morning, late evening) aren't a next thing.
            let now = dayMinutes(input.minutes, dayStartHour: input.dayStartHour)
            let own = dayMinutes(slot.minutes, dayStartHour: input.dayStartHour)
            guard !late, abs(now - own) <= 75 else { return nil }
        }
        return mealItem(slot, usual: usual, planning: false, day: input.day, today: input.today, energy: energy)
    }

    /// A day ahead: every meal with nothing there yet, in the day's order.
    private static func planning(_ input: Input, energy: (Double) -> String) -> [Item] {
        let busy = Set(input.logged + input.planned.map(\.meal))
        let order = input.meals.sorted { (a: MealSlot, b: MealSlot) -> Bool in
            dayMinutes(a.minutes, dayStartHour: input.dayStartHour) < dayMinutes(b.minutes, dayStartHour: input.dayStartHour)
        }
        return order.filter { !busy.contains($0.id) }.map { (slot: MealSlot) -> Item in
            mealItem(slot, usual: input.usual[slot.id], planning: true, day: input.day, today: input.today, energy: energy)
        }
    }

    private static func mealItem(_ slot: MealSlot, usual: Usual?, planning: Bool, day: DayKey, today: DayKey,
                                 energy: (Double) -> String) -> Item {
        // Out of the app a day ahead opens that day (a link's log sheet stays on today or before).
        let dayLink: NinaLink? = day == today ? nil : .today(day: day)
        if let usual {
            let detail = [usual.name, usual.amount, energy(usual.energy)].compactMap { $0 }.filter { !$0.isEmpty }
            return Item(kind: .logUsual(meal: slot.id, item: usual.item),
                        title: (planning ? "Plan " : "") + "\(slot.name) – your usual",
                        subtitle: detail.joined(separator: " · "), symbol: planning ? "calendar.badge.plus" : "plus.circle",
                        emoji: usual.emoji.isEmpty ? slot.emoji : usual.emoji,
                        link: dayLink ?? .log(item: usual.item, meal: slot.id))
        }
        return Item(kind: .logMeal(meal: slot.id), title: (planning ? "Plan " : "Log ") + slot.name,
                    symbol: planning ? "calendar.badge.plus" : "plus.circle", emoji: slot.emoji,
                    link: dayLink ?? .add(meal: slot.id, day: nil, text: nil))
    }

    private static func checksItem(_ input: Input) -> Item? {
        guard input.openChecks > 0 else { return nil }
        let count = input.openChecks
        return Item(kind: .tickChecks(count: count), title: count == 1 ? "1 check left" : "\(count) checks left",
                    subtitle: "Tick off today's checks", symbol: "checklist", link: .today(day: nil))
    }

    /// "Gym day?"; a name ending in "day" isn't doubled ("Rest day?").
    static func dayTypeQuestion(_ name: String) -> String {
        name.lowercased().hasSuffix("day") || name.lowercased().hasSuffix("tag") ? "\(name)?" : "\(name) day?"
    }

    private static func mealSlot(_ id: String, in meals: [MealSlot]) -> MealSlot? {
        meals.first { $0.id == id } ?? MealSlot.defaults.first { $0.id == id }
    }
}

// MARK: Planned food as one question

extension NextUp.Planned {
    /// The id planned food is asked about by (`Planned.id`): foods logged together (a saved meal,
    /// a routine's plan) by their `group`; foods planned one by one by their meal and time
    /// ("meal:dinner@1110"), so one "Eaten as planned?" covers the whole dinner – never one food
    /// of it picked at random.
    public static func groupedID(group: String, meal: String, minutes: Int) -> String {
        group.isEmpty ? "meal:\(meal)@\(minutes)" : group
    }

    /// "Salmon, baked" alone; "Salmon, baked + 2 more" for several, led by the food with the most
    /// energy (the meal's main part, whatever order the foods were planned in; a tie by name).
    /// "+ 2 more" is held together by no-break spaces, so a line that wraps (the watch's Up next,
    /// its Log row) never ends in a lone "+" or starts with "more".
    public static func groupName(_ foods: [(name: String, energy: Double)]) -> String {
        let named = foods.filter { !$0.name.isEmpty }
        guard var lead = named.first else { return "" }
        for food in named.dropFirst() where food.energy > lead.energy || (food.energy == lead.energy && food.name < lead.name) {
            lead = food
        }
        return foods.count <= 1 ? lead.name : "\(lead.name) +\u{00A0}\(foods.count - 1)\u{00A0}more"
    }
}
