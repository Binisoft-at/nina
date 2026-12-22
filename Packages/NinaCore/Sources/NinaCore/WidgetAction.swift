import Foundation

/// A tap on a widget or a control that changes the diary without opening Nina: a glass of water,
/// a daily check, the usual of a meal, planned food eaten – or the Undo of the last of them.
///
/// The widget never writes the diary. Its buttons run intents that hand the action to the app
/// (`NinaWidgetActions` in Shared/Store/WidgetActions.swift): the app writes it through NinaStore
/// like any other change. When an intent ran where the app can't take it (the widget extension),
/// the action waits as one file in the App Group (`WidgetActionQueue`) and the app applies it the
/// next time it runs; until then the widgets draw it as done (`TodaySnapshot.applying`,
/// `CoachSnapshot.applying`). Every action has its own id, so the app applies each exactly once.
public struct WidgetAction: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// The diary day the tap was for (`DayKey` raw value): the widget's day, with the diary's day
    /// start – a tap at 2:00 with the day starting at 4:00 counts for the day before.
    public var day: String
    /// When it was tapped (a glass of water is logged at that time).
    public var at: Date
    public var kind: Kind
    /// Where it was tapped (the app's toast names it); nil: a widget.
    public var source: LastExternalAction.Source?

    public enum Kind: Codable, Equatable, Sendable {
        /// Water; `milliliters` 0: one glass (Settings → Water).
        case addWater(milliliters: Double)
        /// The day's last glass of water goes to the trash.
        case removeLastWater
        /// A daily check of the plan ticked (`done`) or open again.
        case setCheck(id: String, done: Bool)
        /// A one-tap item (`TodaySnapshot.QuickItem`): a saved meal, or a food at its usual amount
        /// (`amount` as written), logged to `meal`. `name` and `energy` let the widget show it at once.
        case logItem(item: String, meal: String, name: String, amount: String?, energy: Double)
        /// Planned food eaten as planned: the NextUp group `id` at `meal` (nil: everything still
        /// planned there).
        case eatPlanned(id: String?, meal: String, name: String, energy: Double)
        /// The Undo of the action `action` (the last one done outside the app, `LastExternalAction`).
        case undo(action: UUID)

        /// A food log the widget can offer to undo (water and checks are undone by tapping again).
        public var isFoodLog: Bool {
            switch self {
            case .logItem, .eatPlanned: true
            default: false
            }
        }

        /// The kcal it adds to the day (food logs only).
        public var energy: Double {
            switch self {
            case .logItem(_, _, _, _, let energy), .eatPlanned(_, _, _, let energy): energy.isFinite ? max(0, energy) : 0
            default: 0
            }
        }

        /// The meal it logs to (food logs only).
        public var meal: String? {
            switch self {
            case .logItem(_, let meal, _, _, _), .eatPlanned(_, let meal, _, _): meal
            default: nil
            }
        }

        /// What it logs ("Usual breakfast"); nil for the others.
        public var name: String? {
            switch self {
            case .logItem(_, _, let name, _, _), .eatPlanned(_, _, let name, _): name
            default: nil
            }
        }
    }

    public init(id: UUID = UUID(), day: DayKey, at: Date, kind: Kind, source: LastExternalAction.Source? = nil) {
        self.id = id
        self.day = day.rawValue
        self.at = at
        self.kind = kind
        self.source = source
    }

    /// A tap at `now` for the day the widget shows: the snapshot's diary day (its day start), else
    /// the calendar day.
    public init(kind: Kind, now: Date = Date(), snapshot: TodaySnapshot?, calendar: Calendar = .current, id: UUID = UUID(),
                source: LastExternalAction.Source? = nil) {
        let day = snapshot?.today(now: now, calendar: calendar) ?? DayKey(date: now, calendar: calendar)
        self.init(id: id, day: day, at: now, kind: kind, source: source)
    }

    /// Where it was tapped, a widget when the file doesn't say.
    public var origin: LastExternalAction.Source { source ?? .widget }

    public var dayKey: DayKey? { DayKey(day) }

    /// How long a waiting action stays valid: the app applies it the next time it runs, but not
    /// days later (a glass from last week shouldn't turn up when Nina is opened again).
    public static let lifetime: TimeInterval = 3 * 86_400

    /// Too old to apply (or from a clock that was far ahead).
    public func isStale(now: Date) -> Bool {
        now.timeIntervalSince(at) > WidgetAction.lifetime || at.timeIntervalSince(now) > 86_400
    }

    /// The undone action's id, for an Undo.
    public var undoneAction: UUID? {
        if case .undo(let id) = kind { return id }
        return nil
    }
}

// MARK: - The queue in the App Group

/// The actions waiting in `<group>/Nina/actions/<uuid>.json` (one file each, written atomically by
/// the widget extension, removed by the app once applied). Plain JSON with ISO 8601 dates, like the
/// snapshots.
public enum WidgetActionQueue {
    /// The folder's name inside `<group>/Nina`.
    public static let folderName = "actions"

    /// "<uuid>.json".
    public static func fileName(for id: UUID) -> String {
        "\(id.uuidString).json"
    }

    /// The id in a file's name; nil for a file that isn't an action.
    public static func id(fromFileName name: String) -> UUID? {
        guard name.hasSuffix(".json") else { return nil }
        return UUID(uuidString: String(name.dropLast(5)))
    }

    public static func encode(_ action: WidgetAction) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(action)
    }

    /// The action in a file; nil when it can't be read (a newer build's kind: left for that build).
    public static func decode(_ data: Data) -> WidgetAction? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetAction.self, from: data)
    }

    /// The actions to apply, in the order they were tapped: stale ones left out, each id once.
    public static func pending(_ actions: [WidgetAction], now: Date) -> [WidgetAction] {
        var seen = Set<UUID>()
        return actions.filter { !$0.isStale(now: now) }
            .sorted { (a: WidgetAction, b: WidgetAction) -> Bool in a.at != b.at ? a.at < b.at : a.id.uuidString < b.id.uuidString }
            .filter { seen.insert($0.id).inserted }
    }

    /// The ids an Undo among `actions` takes back.
    public static func undone(in actions: [WidgetAction]) -> Set<UUID> {
        Set(actions.compactMap(\.undoneAction))
    }
}

// MARK: - Drawing waiting actions

extension TodaySnapshot {
    /// One glass when the file doesn't say (older builds).
    public static let defaultGlass: Double = 250

    /// The glass of water (ml) the widget adds: Settings → Water, else 250 ml.
    public var glass: Double {
        guard let waterGlass, waterGlass.isFinite, waterGlass > 0 else { return TodaySnapshot.defaultGlass }
        return waterGlass
    }

    /// The snapshot with the taps the app hasn't applied yet, as the widget draws them: water and
    /// food on the action's day only, water never below 0. An action and its Undo both waiting
    /// cancel out; an Undo of the last action the app applied (`last`) takes back what it added.
    public func applying(_ pending: [WidgetAction], last: LastExternalAction? = nil) -> TodaySnapshot {
        var snapshot = self
        let waiting = Set(pending.map(\.id))
        let undone = WidgetActionQueue.undone(in: pending)
        for action in pending where action.day == day && !undone.contains(action.id) {
            switch action.kind {
            case .addWater(let milliliters):
                snapshot.add(water: milliliters > 0 && milliliters.isFinite ? milliliters : glass)
            case .removeLastWater:
                snapshot.add(water: -glass)
            case .setCheck:
                break
            case .logItem(let item, let meal, _, _, let energy):
                snapshot.add(food: energy, meal: meal, fromPlanned: false)
                snapshot.quick = snapshot.quick?.filter { $0.id != item && $0.meal != meal }
            case .eatPlanned(_, let meal, _, let energy):
                snapshot.add(food: energy, meal: meal, fromPlanned: true)
            case .undo(let id):
                // Waiting together with the action itself: neither is drawn.
                guard !waiting.contains(id), let last, last.id == id, last.day == day, !last.isUndone else { break }
                snapshot.add(food: -last.effect.energy, meal: nil, fromPlanned: false)
                snapshot.add(water: -last.effect.water)
                if last.effect.planned > 0 {
                    snapshot.plannedEnergy = max(0, (snapshot.plannedEnergy ?? 0) + last.effect.planned)
                }
            }
        }
        return snapshot
    }

    /// Water by `delta` ml (never below 0), the water priority with it.
    mutating func add(water delta: Double) {
        guard delta.isFinite, delta != 0 else { return }
        let total = max(0, water + delta)
        water = total
        focus = focus?.map { (item: FocusItem) -> FocusItem in
            guard item.nutrient == Nutrient.water.rawValue else { return item }
            var changed = item
            changed.value = total
            return changed
        }
    }

    /// Food by `energy` kcal at `meal` (taken from what's planned there when `fromPlanned`).
    mutating func add(food energy: Double, meal: String?, fromPlanned: Bool) {
        guard energy.isFinite, energy != 0 else { return }
        let total = max(0, self.energy + energy)
        self.energy = total
        focus = focus?.map { (item: FocusItem) -> FocusItem in
            guard item.nutrient == Nutrient.energy.rawValue else { return item }
            var changed = item
            changed.value = total
            return changed
        }
        if fromPlanned { plannedEnergy = max(0, (plannedEnergy ?? 0) - energy) }
        guard let meal, energy > 0 else { return }
        if let logged = loggedMeals, !logged.contains(meal) { loggedMeals = logged + [meal] }
        meals = meals?.map { (line: MealLine) -> MealLine in
            guard line.id == meal else { return line }
            var changed = line
            changed.eaten += energy
            if fromPlanned { changed.planned = max(0, changed.planned - energy) }
            changed.isLogged = true
            changed.usual = nil
            return changed
        }
        if next?.meal == meal { next = nil }
    }
}

extension CoachSnapshot {
    /// The snapshot with the check taps the app hasn't applied yet: on the action's day, an open
    /// check ticked or a ticked one open again. A skipped check ("not today") and a check the day
    /// doesn't have stay as they are.
    public func applying(_ pending: [WidgetAction]) -> CoachSnapshot {
        var snapshot = self
        let undone = WidgetActionQueue.undone(in: pending)
        for action in pending where !undone.contains(action.id) {
            guard case .setCheck(let id, let done) = action.kind,
                  let dayIndex = snapshot.days.firstIndex(where: { $0.day == action.day }),
                  let checkIndex = snapshot.days[dayIndex].checks.firstIndex(where: { $0.id == id }) else { continue }
            let state = snapshot.days[dayIndex].checks[checkIndex].state
            guard state != .skipped else { continue }
            snapshot.days[dayIndex].checks[checkIndex].state = done ? .done : .open
        }
        return snapshot
    }
}

// MARK: - The widget's Undo

/// "Added Usual breakfast · 456 kcal" with Undo: a food log done from a widget, for a short while
/// after (`LastExternalAction.widgetWindow`) – waiting for the app or already applied.
public struct WidgetUndoOffer: Equatable, Sendable {
    /// The action an Undo takes back (`WidgetAction.Kind.undo`).
    public var actionID: UUID
    public var text: String
    /// The offer is gone from this moment on.
    public var until: Date

    public init(actionID: UUID, text: String, until: Date) {
        self.actionID = actionID
        self.text = text
        self.until = until
    }

    /// The offer at `date` for the day `day`: a waiting food log (newest first), else the last
    /// action the app applied while its window lasts – none once an Undo for it waits.
    /// `energy` writes kcal.
    public static func current(at date: Date, day: String, pending: [WidgetAction], last: LastExternalAction?,
                               energy: (Double) -> String = NextUp.kcal) -> WidgetUndoOffer? {
        let undone = WidgetActionQueue.undone(in: pending)
        let waiting = pending.filter { (action: WidgetAction) -> Bool in
            action.kind.isFoodLog && action.day == day && !undone.contains(action.id)
                && date < action.at.addingTimeInterval(LastExternalAction.widgetWindow)
        }
        if let newest = waiting.max(by: { $0.at < $1.at }) {
            let name = newest.kind.name ?? "Food"
            return WidgetUndoOffer(actionID: newest.id, text: "Added \(name) · \(energy(newest.kind.energy))",
                                   until: newest.at.addingTimeInterval(LastExternalAction.widgetWindow))
        }
        guard let last, last.day == day, !undone.contains(last.id), last.offersUndoInWidget(at: date) else { return nil }
        return WidgetUndoOffer(actionID: last.id, text: last.text, until: last.widgetUntil)
    }
}
