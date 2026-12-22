import Foundation

/// The widgets' kinds in one place, so the iPhone app, the watch and the widget extensions name
/// them alike: what reloads when today's numbers change, what when the coach's do.
public enum WidgetKinds {
    /// Today (calories, priorities, water, the next thing): Home Screen, Lock Screen, watch face.
    public static let today = "NinaToday"
    /// Water with + and − (Home Screen, Lock Screen).
    public static let water = "NinaWater"
    /// The coach widget.
    public static let coach = "NinaCoach"
    /// One nutrient's progress.
    public static let nutrient = "NinaNutrient"
    /// The week.
    public static let week = "NinaWeek"
    /// Favourites to log with one tap.
    public static let quickLog = "NinaQuickLog"

    /// Every kind drawn from today's snapshot (`today.json`): reloaded when today's numbers change.
    /// A kind no widget has (yet) costs nothing.
    public static let todayData: [String] = [today, water, nutrient, week, quickLog, log]

    /// The Add Water control (Control Center, Lock Screen, Action button; the watch shows the
    /// iPhone's controls too).
    public static let waterControl = "NinaControl.addWater"
    /// Controls that show a value from today's snapshot: reloaded with it.
    public static let todayControls: [String] = [waterControl]

    /// The watch's Log launcher (a complication that opens the log screen).
    public static let log = "NinaLog"
    /// The Daily Check control (one check of the plan, ticked from Control Center or the Lock
    /// Screen): reloaded with the coach's snapshot.
    public static let checkControl = "NinaControl.check"
    /// The Log a Favorite control: reloaded with the Quick Log list.
    public static let favoriteControl = "NinaControl.logFavorite"
}

extension TodaySnapshot {
    /// One meal of the day as the large widget lists it.
    public struct MealRow: Equatable, Sendable, Identifiable {
        public var slot: MealSlot
        public var line: MealLine

        public init(slot: MealSlot, line: MealLine) {
            self.slot = slot
            self.line = line
        }

        public var id: String { slot.id }
    }

    /// A meal's slot: the snapshot's (Settings → Meals), else the built-in one; nil for an id
    /// neither knows.
    public func mealSlot(_ id: String) -> MealSlot? {
        (mealSlots ?? []).first { $0.id == id } ?? MealSlot.defaults.first { $0.id == id }
    }

    /// The meal to log to at `date` (`MealSlot.suggested(atMinutes:in:logged:)`, knowing what is
    /// logged); nil in a file of an older build, which has no meals.
    public func mealOfTheHour(at date: Date, calendar: Calendar = .current) -> MealSlot? {
        guard let slots = mealSlots, !slots.isEmpty else { return nil }
        return MealSlot.suggested(atMinutes: ClockTime.minutes(of: date, calendar: calendar), in: slots, logged: loggedMeals ?? [])
    }

    /// Log Food on the meal that fits `date` (nina://add?meal=lunch); without meals nina://add.
    public func addLink(at date: Date, calendar: Calendar = .current) -> NinaLink {
        .add(meal: mealOfTheHour(at: date, calendar: calendar)?.id, day: nil, text: nil)
    }

    /// The day's meals in the order the day runs (at most `limit`), each with what is eaten and
    /// planned there and its usual; a meal the file has no line for shows empty.
    public func mealRows(limit: Int = 4) -> [MealRow] {
        let dayStart = dayStartHour ?? 0
        let slots = (mealSlots ?? MealSlot.defaults).sorted { (a: MealSlot, b: MealSlot) -> Bool in
            ClockTime.diaryMinutes(a.minutes, dayStartHour: dayStart) < ClockTime.diaryMinutes(b.minutes, dayStartHour: dayStart)
        }
        let lines = Dictionary((meals ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let logged = Set(loggedMeals ?? [])
        return slots.prefix(max(0, limit)).map { (slot: MealSlot) -> MealRow in
            MealRow(slot: slot, line: lines[slot.id] ?? MealLine(id: slot.id, isLogged: logged.contains(slot.id)))
        }
    }

    /// The day's next thing as the widget shows it at `date`. The app wrote `next` when it last
    /// ran; as the hours go by the meal of the hour moves on, so a meal thing (or "All done", or
    /// nothing on a new day) is worked out again from the snapshot's meals: planned food there
    /// ("Eaten as planned?"), else its usual, else "Log Lunch" – none for a meal already logged or
    /// Snacks far from their time. The weigh-in goes once `weighInOpen` is false (the coach's
    /// snapshot knows its cutoff). Everything else stays as written.
    public func nextShown(at date: Date, weighInOpen: Bool? = nil, calendar: Calendar = .current) -> Next? {
        let rethinks: Bool
        switch next?.kind {
        case nil, "logUsual"?, "logMeal"?, "none"?: rethinks = true
        case "weighIn"?: rethinks = weighInOpen == false
        default: rethinks = false
        }
        guard rethinks, let hour = mealOfTheHour(at: date, calendar: calendar) else {
            return next?.kind == "weighIn" && weighInOpen == false ? nil : next
        }
        let isLogged = (loggedMeals ?? []).contains(hour.id)
        if let next, next.meal == hour.id, next.kind != "none", !isLogged { return next }
        if let fresh = mealNext(hour, at: date, calendar: calendar) { return fresh }
        switch next?.kind {
        case "logUsual"?, "logMeal"?, "weighIn"?: return nil
        default: return next
        }
    }

    /// The next thing for `slot`: its planned food, its usual or "Log <meal>".
    func mealNext(_ slot: MealSlot, at date: Date, calendar: Calendar) -> Next? {
        let line = (meals ?? []).first { $0.id == slot.id }
        if let line, line.planned > 0 {
            return Next(kind: "confirmPlanned", title: "Eaten as planned?", subtitle: "\(slot.name) · \(NextUp.kcal(line.planned))",
                        symbol: "checkmark.circle", emoji: slot.emoji, meal: slot.id, link: NinaLink.today(day: nil).string,
                        energy: line.planned, name: slot.name)
        }
        if (loggedMeals ?? []).contains(slot.id) || line?.isLogged == true { return nil }
        let usual = line?.usual ?? quick?.first { $0.meal == slot.id }
        if let usual {
            let detail = [usual.name, usual.amount, NextUp.kcal(usual.energy)].compactMap { $0 }.filter { !$0.isEmpty }
            return Next(kind: "logUsual", title: "\(slot.name) – your usual", subtitle: detail.joined(separator: " · "),
                        symbol: "plus.circle", emoji: usual.emoji.isEmpty ? slot.emoji : usual.emoji, meal: slot.id,
                        link: usual.link, target: usual.id, energy: usual.energy, name: usual.name)
        }
        if slot.id == MealSlot.snack.id {
            // Snacks as the clock's filler (early morning, late evening) aren't a next thing.
            let dayStart = dayStartHour ?? 0
            let now = ClockTime.diaryMinutes(ClockTime.minutes(of: date, calendar: calendar), dayStartHour: dayStart)
            let own = ClockTime.diaryMinutes(slot.minutes, dayStartHour: dayStart)
            guard abs(now - own) <= 75 else { return nil }
        }
        return Next(kind: "logMeal", title: "Log \(slot.name)", symbol: "plus.circle", emoji: slot.emoji, meal: slot.id,
                    link: NinaLink.add(meal: slot.id, day: nil, text: nil).string)
    }

    /// The one-tap item `id` of the snapshot (its usual of a meal or a one-tap item).
    public func quickItem(_ id: String) -> QuickItem? {
        quick?.first { $0.id == id } ?? meals?.compactMap(\.usual).first { $0.id == id }
    }
}

/// What the medium and large widgets' action line shows at a moment: the Undo of a food just
/// logged from a widget, the morning weigh-in, the day's next thing (`nextShown`), the coach's
/// next open check, else "All done for now".
public enum WidgetCapsule: Equatable, Sendable {
    case undo(WidgetUndoOffer)
    case weighIn
    case next(TodaySnapshot.Next)
    case check(CoachSnapshot.Check)
    case allDone

    /// `nextCheck`: the coach's first open check then (nil without a plan, while paused or
    /// outdated); `weighIn`: the coach's weigh-in is open then (nil: the coach doesn't say).
    public static func at(_ date: Date, snapshot: TodaySnapshot, undo: WidgetUndoOffer? = nil, weighIn: Bool? = nil,
                          nextCheck: CoachSnapshot.Check? = nil, calendar: Calendar = .current) -> WidgetCapsule {
        if let undo, date < undo.until { return .undo(undo) }
        if weighIn == true { return .weighIn }
        let next = snapshot.nextShown(at: date, weighInOpen: weighIn, calendar: calendar)
        switch next?.kind {
        case "tickChecks"?, "none"?, nil:
            if let nextCheck { return .check(nextCheck) }
            if let next, next.kind == "tickChecks" { return .next(next) }
            return .allDone
        case "weighIn"?:
            return .weighIn
        default:
            return next.map(WidgetCapsule.next) ?? .allDone
        }
    }

    /// The one-tap item behind a "logUsual" next thing (the usual of its meal), from the
    /// snapshot's lists, else made from the next thing itself; nil for other kinds.
    public static func usual(of next: TodaySnapshot.Next, in snapshot: TodaySnapshot) -> TodaySnapshot.QuickItem? {
        guard next.kind == "logUsual", let target = next.target, !target.isEmpty else { return nil }
        if let item = snapshot.quickItem(target) { return item }
        return TodaySnapshot.QuickItem(id: target, name: next.name ?? next.title, emoji: next.emoji ?? "", energy: next.energy ?? 0,
                                       meal: next.meal, isSavedMeal: target.hasPrefix("recipe:"), link: next.link)
    }
}
