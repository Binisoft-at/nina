import Foundation

// Round 9: which day and meal Log Food logs to. It starts from how the person came in (the bar on
// Today names the day on screen, a meal card its meal, a reminder or link its own day, anything
// else today), then words in the text override it ("gestern Abend"), and a day or meal picked by
// hand overrides the words. The bar, the destination line, the toast and the AI request always
// name the day, so the person sees what Nina understood before anything is logged.

/// How the person came to Log Food.
public enum LogEntryPoint: Equatable, Hashable, Sendable {
    /// The bar or the toolbar + on the Today tab: the day on screen.
    case shown(day: DayKey)
    /// A meal card's ⊕, its name menu, its chips, Edit on a Nina row.
    case meal(day: DayKey, meal: String)
    /// nina://add (a reminder's Log Now / Type It…, a widget row, Handoff, a control with a meal).
    case link(day: DayKey?, meal: String?)
    /// The bar on another tab, the Search tab, a quick action, Control Center, the Action button, Siri, a cold launch.
    case elsewhere
    /// Round 10: a spoken check-in with Nina ("Talk to Nina", the evening check-in) about `day`. The
    /// text is speech recognition: it may be misheard, and each part may name its own meal.
    case call(day: DayKey)
    /// The food camera (round 10): a photo of a meal, opened on `day` – from the bar or the toolbar
    /// (no meal: the meal of the hour, as the bar) or from a meal card (its meal).
    case photo(day: DayKey, meal: String?)

    /// The AI's "Came in:" line: "the bar on Today, showing yesterday".
    public func spoken(today: DayKey, calendar: Calendar = .current) -> String {
        switch self {
        case .shown(let day):
            return "the bar on Today, showing \(LogTarget.spokenDay(day, today: today, calendar: calendar))"
        case .meal(let day, let meal):
            return "the \(meal) meal card on Today, showing \(LogTarget.spokenDay(day, today: today, calendar: calendar))"
        case .link(let day, let meal):
            var parts: [String] = []
            if let day { parts.append("day \(LogTarget.spokenDay(day, today: today, calendar: calendar))") }
            if let meal, !meal.isEmpty { parts.append("meal \(meal)") }
            return parts.isEmpty ? "a reminder or link" : "a reminder or link (\(parts.joined(separator: ", ")))"
        case .elsewhere:
            return "outside Today (another tab, a shortcut, Siri or a fresh start), so today"
        case .call(let day):
            return "a spoken check-in with Nina about \(LogTarget.spokenDay(day, today: today, calendar: calendar)). "
                + "The text is speech recognition and may be misheard: read words by how they sound (an Austrian "
                + "food word can come out as an English one), and log each part to the meal or day it names"
        case .photo(let day, let meal):
            let shown = LogTarget.spokenDay(day, today: today, calendar: calendar)
            if let meal, !meal.isEmpty { return "a photo from the food camera for the \(meal) meal, showing \(shown)" }
            return "a photo from the food camera on Today, showing \(shown)"
        }
    }
}

/// The day and meal Log Food logs to, and where each came from.
public struct LogTarget: Equatable, Hashable, Sendable {
    public enum DaySource: String, Sendable { case screen, mealCard, link, today, words, picked, call }
    public enum MealSource: String, Sendable { case mealCard, link, clock, firstEmpty, firstUnplanned, words, time, picked }

    public var day: DayKey
    /// A meal slot id.
    public var meal: String
    /// A typed clock time ("um 19:30"), minutes after midnight.
    public var minutes: Int?
    public var daySource: DaySource
    public var mealSource: MealSource

    public init(day: DayKey, meal: String, minutes: Int? = nil, daySource: DaySource, mealSource: MealSource) {
        self.day = day
        self.meal = meal
        self.minutes = minutes
        self.daySource = daySource
        self.mealSource = mealSource
    }

    /// Days back (as `AIAssistant.pastDays`).
    public static let pastLimit = 30
    /// Days ahead (as `AIAssistant.futureDays`).
    public static let futureLimit = 60
    /// On today, a meal named in words is planned when its usual time is more than this many
    /// minutes ahead ("heute Abend Pizza" at 10:00).
    public static let plannedAfter = 60

    // MARK: Working it out

    /// Where Log Food starts. `logged`/`planned`: meal ids with eaten-or-skipped / planned food on a day.
    public static func base(_ entry: LogEntryPoint, today: DayKey, nowMinutes: Int, meals: [MealSlot],
                            dayMeals: (DayKey) -> (logged: Set<String>, planned: Set<String>),
                            calendar: Calendar = .current) -> LogTarget {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        let first = today.adding(days: -pastLimit, calendar: calendar)
        let last = today.adding(days: futureLimit, calendar: calendar)
        let day: DayKey
        let daySource: DaySource
        var named: String?
        var namedSource = MealSource.mealCard
        switch entry {
        case .shown(let shown):
            day = min(max(shown, first), last)
            daySource = .screen
        case .meal(let card, let meal):
            day = card
            daySource = .mealCard
            named = meal
            namedSource = .mealCard
        case .link(let linked, let meal):
            day = max(min(linked ?? today, today), first)
            daySource = linked == nil ? .today : .link
            named = meal
            namedSource = .link
        case .elsewhere:
            day = today
            daySource = .today
        case .call(let called):
            // A check-in is about today or a day before it, never one ahead.
            day = max(min(called, today), first)
            daySource = .call
        case .photo(let shown, let meal):
            // As the bar (the day on screen) – and a meal card's meal when it came from one.
            day = min(max(shown, first), last)
            daySource = .screen
            named = meal
            namedSource = .mealCard
        }
        if let named, slots.contains(where: { $0.id == named }) {
            return LogTarget(day: day, meal: named, daySource: daySource, mealSource: namedSource)
        }
        let (meal, source) = usualMeal(on: day, today: today, nowMinutes: nowMinutes, meals: slots, dayMeals: dayMeals)
        return LogTarget(day: day, meal: meal, daySource: daySource, mealSource: source)
    }

    /// The meal when nothing names one: on today the clock (a late breakfast is still breakfast),
    /// on a past day the first main meal with nothing logged, on a day ahead the first meal with
    /// nothing planned – else the clock.
    static func usualMeal(on day: DayKey, today: DayKey, nowMinutes: Int, meals: [MealSlot],
                          dayMeals: (DayKey) -> (logged: Set<String>, planned: Set<String>)) -> (String, MealSource) {
        let inOrder = meals.enumerated().sorted { lhs, rhs in
            lhs.element.minutes != rhs.element.minutes ? lhs.element.minutes < rhs.element.minutes : lhs.offset < rhs.offset
        }.map(\.element)
        let facts = dayMeals(day)
        if day == today {
            return (MealSlot.suggested(atMinutes: nowMinutes, in: meals, logged: Array(facts.logged)).id, .clock)
        }
        if day < today {
            if let empty = inOrder.first(where: { $0.id != MealSlot.snack.id && !facts.logged.contains($0.id) }) {
                return (empty.id, .firstEmpty)
            }
        } else if let open = inOrder.first(where: { !facts.planned.contains($0.id) && !facts.logged.contains($0.id) }) {
            return (open.id, .firstUnplanned)
        }
        return (MealSlot.suggested(atMinutes: nowMinutes, in: meals).id, .clock)
    }

    /// The target with what the text says: a day in the words (unless a day was picked by hand)
    /// replaces the day – and the meal is worked out again for it unless a meal word or a picked
    /// meal holds it; a meal word (unless a meal was picked) replaces the meal; a time with no meal
    /// word picks the meal by the clock and is kept as the entry's time.
    public func applying(_ reading: OmniText.Reading, pickedDay: Bool, pickedMeal: Bool, today: DayKey, nowMinutes: Int,
                         meals: [MealSlot], dayMeals: (DayKey) -> (logged: Set<String>, planned: Set<String>),
                         calendar: Calendar = .current) -> LogTarget {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        var result = self
        if pickedDay { result.daySource = .picked }
        if pickedMeal { result.mealSource = .picked }
        let mealWord = reading.meal.flatMap { id in slots.contains { $0.id == id } ? id : nil }
        if let day = reading.day, !pickedDay {
            let first = today.adding(days: -Self.pastLimit, calendar: calendar)
            let last = today.adding(days: Self.futureLimit, calendar: calendar)
            if day >= first, day <= last {
                let moved = day != result.day
                result.day = day
                result.daySource = .words
                if moved, mealWord == nil, !pickedMeal {
                    let (meal, source) = Self.usualMeal(on: day, today: today, nowMinutes: nowMinutes, meals: slots,
                                                         dayMeals: dayMeals)
                    result.meal = meal
                    result.mealSource = source
                    result.minutes = nil
                }
            }
        }
        if let mealWord, !pickedMeal {
            result.meal = mealWord
            result.mealSource = .words
        }
        if let minutes = reading.minutes {
            result.minutes = minutes
            if mealWord == nil, !pickedMeal {
                result.meal = MealSlot.suggested(atMinutes: minutes, in: slots).id
                result.mealSource = .time
            }
        }
        return result
    }

    // MARK: What it logs as

    /// Planned on a day ahead; on today planned only when the meal came from words and its usual
    /// time is more than 60 minutes ahead ("heute Abend Pizza" at 10:00) – or a typed time is; else eaten.
    public func status(today: DayKey, nowMinutes: Int, meals: [MealSlot]) -> EntryStatus {
        if day > today { return .planned }
        guard day == today else { return .eaten }
        switch mealSource {
        case .words:
            let slots = meals.isEmpty ? MealSlot.defaults : meals
            guard let slot = slots.first(where: { $0.id == meal }) else { return .eaten }
            return (minutes ?? slot.minutes) - nowMinutes > Self.plannedAfter ? .planned : .eaten
        case .time:
            guard let minutes else { return .eaten }
            return minutes - nowMinutes > Self.plannedAfter ? .planned : .eaten
        default:
            return .eaten
        }
    }

    // MARK: Words for the bar and the AI

    /// "Today's Lunch – what did you eat?", "Yesterday's Breakfast – what did you eat?",
    /// "Monday's Dinner – what did you eat?" (2–6 days back), "21 Dec · Breakfast – what did you eat?",
    /// "Plan tomorrow's Dinner…", "Plan Thursday's Dinner…", "Plan 3 Jan · Lunch…". Always names the day.
    public func barPrompt(today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> String {
        let name = Self.mealName(meal, in: meals)
        let offset = today.days(to: day, calendar: calendar)
        switch offset {
        case 0: return "Today's \(name) – what did you eat?"
        case -1: return "Yesterday's \(name) – what did you eat?"
        case -6 ... -2: return "\(Self.weekdayName(day, calendar: calendar))'s \(name) – what did you eat?"
        case 1: return "Plan tomorrow's \(name)…"
        case 2...6: return "Plan \(Self.weekdayName(day, calendar: calendar))'s \(name)…"
        default:
            return offset < 0 ? "\(Self.dateText(day)) · \(name) – what did you eat?" : "Plan \(Self.dateText(day)) · \(name)…"
        }
    }

    /// The bar's middle step when the question doesn't fit (`barPrompt` → this → `barCompact` →
    /// `barShort`):
    /// "Log today's Breakfast…", "Log yesterday's Breakfast…", "Log Monday's Dinner…" (2–6 days
    /// back), "Log 21 Dec · Breakfast…", "Plan tomorrow's Dinner…", "Plan Thursday's Dinner…",
    /// "Plan 3 Jan · Lunch…". Still names the day and still invites a tap.
    public func barMedium(today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> String {
        let name = Self.mealName(meal, in: meals)
        let offset = today.days(to: day, calendar: calendar)
        switch offset {
        case 0: return "Log today's \(name)…"
        case -1: return "Log yesterday's \(name)…"
        case -6 ... -2: return "Log \(Self.weekdayName(day, calendar: calendar))'s \(name)…"
        case 1: return "Plan tomorrow's \(name)…"
        case 2...6: return "Plan \(Self.weekdayName(day, calendar: calendar))'s \(name)…"
        default:
            return offset < 0 ? "Log \(Self.dateText(day)) · \(name)…" : "Plan \(Self.dateText(day)) · \(name)…"
        }
    }

    /// The step between `barMedium` and `barShort` (round 10: Today's field shares its row with
    /// 📷 🎙 💧): "Today's Lunch…", "Yesterday's Breakfast…", "Monday's Dinner…" (within 6 days),
    /// "21 Dec · Breakfast…", "Tomorrow's Dinner…". Still names the day and the meal, and the "…"
    /// still invites a tap.
    public func barCompact(today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> String {
        let name = Self.mealName(meal, in: meals)
        switch today.days(to: day, calendar: calendar) {
        case 0: return "Today's \(name)…"
        case -1: return "Yesterday's \(name)…"
        case 1: return "Tomorrow's \(name)…"
        case -6 ... -2, 2...6: return "\(Self.weekdayName(day, calendar: calendar))'s \(name)…"
        default: return "\(Self.dateText(day)) · \(name)…"
        }
    }

    /// "Yesterday · Breakfast", "Today · Lunch", "Thu · Dinner" (within 6 days), "21 Dec · Breakfast".
    public func barShort(today: DayKey, meals: [MealSlot], calendar: Calendar = .current) -> String {
        "\(Self.shortDayText(day, today: today, calendar: calendar)) · \(Self.mealName(meal, in: meals))"
    }

    /// The AI's target line: "2026-12-22 (Tuesday, yesterday) · meal dinner (Dinner, usual 18:30) · eaten.
    /// Chosen from: the words “gestern Abend”." (or "the day on screen", "the Lunch card", "a reminder or link",
    /// "the time of day", "the first meal with nothing logged that day").
    public func reasonText(status: EntryStatus, reading: OmniText.Reading?, meals: [MealSlot],
                           today: DayKey, calendar: Calendar = .current) -> String {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        let weekday = Weekdays.longNames[day.weekday(calendar: calendar) - 1]
        var dayText = "\(day.rawValue) (\(weekday)"
        switch today.days(to: day, calendar: calendar) {
        case 0: dayText += ", today"
        case -1: dayText += ", yesterday"
        case 1: dayText += ", tomorrow"
        default: break
        }
        dayText += ")"
        var mealText = "meal \(meal)"
        if let slot = slots.first(where: { $0.id == meal }) {
            mealText += " (\(slot.name), usual \(ClockTime.text(slot.minutes)))"
        }
        var line = "\(dayText) · \(mealText)"
        if let minutes { line += " · at \(ClockTime.text(minutes))" }
        line += " · \(status.rawValue)."
        var sources: [String] = []
        if daySource == .words || mealSource == .words {
            sources.append(Self.wordsPhrase(reading, day: daySource == .words, meal: mealSource == .words)
                ?? "the words in the text")
        }
        if daySource != .words { sources.append(Self.phrase(daySource, meal: meal, meals: slots)) }
        if mealSource != .words { sources.append(Self.phrase(mealSource, meal: meal, meals: slots, reading: reading)) }
        var seen = Set<String>()
        let distinct = sources.filter { seen.insert($0).inserted }
        if !distinct.isEmpty { line += " Chosen from: " + distinct.joined(separator: " and ") + "." }
        return line
    }

    // MARK: Helpers

    static func mealName(_ id: String, in meals: [MealSlot]) -> String {
        let slots = meals.isEmpty ? MealSlot.defaults : meals
        return slots.first { $0.id == id }?.name ?? id
    }

    static func weekdayName(_ day: DayKey, calendar: Calendar) -> String {
        Weekdays.longNames[day.weekday(calendar: calendar) - 1]
    }

    /// "21 Dec".
    static func dateText(_ day: DayKey) -> String {
        "\(day.day) \(AIAssistant.monthNames[max(0, min(11, day.month - 1))])"
    }

    /// "Today", "Yesterday", "Tomorrow", "Thu" (within 6 days), "21 Dec".
    static func shortDayText(_ day: DayKey, today: DayKey, calendar: Calendar) -> String {
        let offset = today.days(to: day, calendar: calendar)
        switch offset {
        case 0: return "Today"
        case -1: return "Yesterday"
        case 1: return "Tomorrow"
        case -6...6: return Weekdays.shortNames[day.weekday(calendar: calendar) - 1]
        default: return dateText(day)
        }
    }

    /// "today", "yesterday", "tomorrow", "2026-12-19 (Saturday)" – for the AI's lines.
    static func spokenDay(_ day: DayKey, today: DayKey, calendar: Calendar) -> String {
        switch today.days(to: day, calendar: calendar) {
        case 0: return "today"
        case -1: return "yesterday"
        case 1: return "tomorrow"
        default: return "\(day.rawValue) (\(weekdayName(day, calendar: calendar)))"
        }
    }

    /// "the words “gestern Abend”" for what the text named.
    static func wordsPhrase(_ reading: OmniText.Reading?, day: Bool, meal: Bool) -> String? {
        guard let reading else { return nil }
        var parts: [String] = []
        if day, let word = reading.dayWord, !word.isEmpty { parts.append(word) }
        if meal, let word = reading.mealWord, !word.isEmpty, !parts.contains(word) { parts.append(word) }
        guard !parts.isEmpty else { return "the words in the text" }
        let text = parts.joined(separator: " ")
        return (text.contains(" ") ? "the words" : "the word") + " \u{201C}\(text)\u{201D}"
    }

    static func phrase(_ source: DaySource, meal: String, meals: [MealSlot]) -> String {
        switch source {
        case .screen: "the day on screen"
        case .mealCard: "the \(mealName(meal, in: meals)) card"
        case .link: "a reminder or link"
        case .today: "today, the default"
        case .words: "the words in the text"
        case .picked: "the day picked by hand"
        case .call: "the check-in with Nina"
        }
    }

    static func phrase(_ source: MealSource, meal: String, meals: [MealSlot], reading: OmniText.Reading?) -> String {
        switch source {
        case .mealCard: "the \(mealName(meal, in: meals)) card"
        case .link: "a reminder or link"
        case .clock: "the time of day"
        case .firstEmpty: "the first meal with nothing logged that day"
        case .firstUnplanned: "the first meal with nothing planned that day"
        case .words: "the words in the text"
        case .time: reading?.minutes.map { "the time typed (\(ClockTime.text($0)))" } ?? "the time typed"
        case .picked: "the meal picked by hand"
        }
    }
}
