import Foundation

/// The small summary widgets and watch complications read from the shared App Group
/// (`<group>/Nina/today.json`). Only today's numbers – never the diary itself.
public struct TodaySnapshot: Codable, Equatable, Sendable {
    public static let fileName = "today.json"

    public var day: String
    public var energy: Double
    public var energyGoal: Double
    public var protein: Double
    public var proteinGoal: Double
    public var carbs: Double
    public var carbsGoal: Double
    public var fat: Double
    public var fatGoal: Double
    public var water: Double
    public var waterGoal: Double
    /// "Lunch · 12:30" – the next planned meal, if any.
    public var nextPlanned: String?
    /// Always "kcal" now. Kept so files written by older builds (which could say "kJ") still read.
    public var energyUnit: String
    public var updatedAt: Date
    // The coach plan's day type of the day (calorie cycling); nil without day types. Optional, so
    // a file written by an older build still reads.
    public var dayTypeID: String?
    public var dayTypeName: String?
    /// "🏋️" – shown in front of the numbers on the widget and the watch face.
    public var dayTypeEmoji: String?
    /// Picked by hand rather than by the schedule.
    public var dayTypeIsManual: Bool?
    /// The next day's goals and day type, for the widget's entry after the day changes.
    public var tomorrow: Goals?
    /// The hour the diary day starts (Settings → Day starts at); nil in files of older builds,
    /// which means midnight. The widget's day and its change follow it.
    public var dayStartHour: Int?
    /// The planned meals still to come today and tomorrow, so the widget's "next planned" line
    /// moves on by itself (`timeline`); nil in files of older builds.
    public var planned: [PlannedItem]?
    /// The priorities (Goals & Plan → Shown first) with the day's values and goals, in order; nil
    /// in files of older builds, which show protein, carbs and fat (`focusValues`).
    public var focus: [FocusItem]?

    // Round 7 – every field optional, so a file of an older build still reads (and an older build
    // reads a newer file: unknown keys are skipped).

    /// The day's next thing (`NextUp.first`) when the snapshot was written: "Lunch – your usual";
    /// nil in files of older builds and on an emptied day.
    public var next: Next?
    /// One glass of water (ml, Settings → Water), for the water widget's "+ glass"; nil in files of
    /// older builds.
    public var waterGlass: Double?
    /// The kcal planned on the day but not eaten yet; nil in files of older builds.
    public var plannedEnergy: Double?
    /// Up to four one-tap items (the usual of the meal of the hour first); nil when not worked out
    /// (older builds, a save in the background) – an empty list means none.
    public var quick: [QuickItem]?
    /// The meals (Settings → Meals), so the widget knows the meal of the hour at any moment
    /// (`WidgetDay`); nil in files of older builds.
    public var mealSlots: [MealSlot]?
    /// The meals with something eaten or skipped on the day (planned food doesn't count); nil in
    /// files of older builds.
    public var loggedMeals: [String]?
    /// Every meal of the day with its eaten and planned kcal and its usual (the large widget); nil
    /// in files of older builds.
    public var meals: [MealLine]?
    /// The Nutrient widget's nutrients (`WidgetNutrients.offered`) with the day's values and goals
    /// (0 = no goal set); nil in files of older builds.
    public var nutrients: [FocusItem]?
    /// The other days of today's week, Monday to Sunday without today (its numbers are the
    /// snapshot's own): the Week widget (`WidgetWeek`); nil in files of older builds.
    public var week: [WeekDay]?

    /// The day's next thing as the file keeps it (`NextUp.Item`).
    public struct Next: Codable, Equatable, Sendable {
        /// `NextUp.Kind.name`: "confirmPlanned", "logUsual", "logMeal", "answerDayType", "weighIn",
        /// "tickChecks", "water", "none" – one a newer build adds is shown by its title and link.
        public var kind: String
        public var title: String
        public var subtitle: String?
        public var symbol: String?
        public var emoji: String?
        /// The meal it is about, if any.
        public var meal: String?
        /// A nina:// link (`NinaLink`).
        public var link: String
        /// What one tap acts on, where the widget can act itself: the planned food's NextUp id
        /// ("confirmPlanned"), the usual's item ("logUsual"); nil otherwise and in files of older builds.
        public var target: String?
        /// The kcal of that planned food or usual (the widget shows the tap at once); nil otherwise.
        public var energy: Double?
        /// Its name ("Usual breakfast", "Pasta + 2 more") for the message after the tap; nil otherwise.
        public var name: String?

        public init(kind: String, title: String, subtitle: String? = nil, symbol: String? = nil, emoji: String? = nil,
                    meal: String? = nil, link: String, target: String? = nil, energy: Double? = nil, name: String? = nil) {
            self.kind = kind
            self.title = title
            self.subtitle = subtitle
            self.symbol = symbol
            self.emoji = emoji
            self.meal = meal
            self.link = link
            self.target = target
            self.energy = energy
            self.name = name
        }

        public init(_ item: NextUp.Item, energy: Double? = nil) {
            self.init(kind: item.kind.name, title: item.title, subtitle: item.subtitle, symbol: item.symbol, emoji: item.emoji,
                      meal: item.kind.meal, link: item.link.string, target: Next.target(of: item.kind), energy: energy)
        }

        /// The planned food's id or the usual's item; nil for the other kinds.
        static func target(of kind: NextUp.Kind) -> String? {
            switch kind {
            case .confirmPlanned(let id, _): id
            case .logUsual(_, let item): item
            default: nil
            }
        }

        /// The link read back; nil for one this build doesn't know.
        public var ninaLink: NinaLink? { NinaLink.parse(link) }
    }

    /// A one-tap item: a saved meal or a food at its usual amount.
    public struct QuickItem: Codable, Equatable, Sendable, Identifiable {
        /// Opaque: the `FoodRef` raw value ("recipe:<uuid>", "usda:09040").
        public var id: String
        public var name: String
        public var emoji: String
        public var energy: Double
        /// The meal it logs to (its usual one); nil: the meal of the hour.
        public var meal: String?
        /// A food's usual amount as written ("2 slices", "150 g"); nil for a saved meal.
        public var amount: String?
        public var isSavedMeal: Bool
        /// A nina:// link that opens it in the log sheet (`NinaLink.log`).
        public var link: String

        public init(id: String, name: String, emoji: String, energy: Double, meal: String? = nil, amount: String? = nil,
                    isSavedMeal: Bool = false, link: String) {
            self.id = id
            self.name = name
            self.emoji = emoji
            self.energy = energy
            self.meal = meal
            self.amount = amount
            self.isSavedMeal = isSavedMeal
            self.link = link
        }

        /// The usual of `meal` (`NextUp.Usual`), opening its log sheet page.
        public init(_ usual: NextUp.Usual, meal: String?) {
            self.init(id: usual.item, name: usual.name, emoji: usual.emoji, energy: usual.energy, meal: meal, amount: usual.amount,
                      isSavedMeal: usual.isSavedMeal, link: NinaLink.log(item: usual.item, meal: meal).string)
        }
    }

    /// One meal of the day (the large widget): what is eaten and planned there, and its usual.
    public struct MealLine: Codable, Equatable, Sendable, Identifiable {
        /// The meal's id (`MealSlot.id`).
        public var id: String
        /// kcal eaten there.
        public var eaten: Double
        /// kcal planned there and not eaten yet.
        public var planned: Double
        /// Something is eaten or skipped there.
        public var isLogged: Bool
        /// Its usual (a saved meal or a food at its usual amount), when nothing is there yet.
        public var usual: QuickItem?

        public init(id: String, eaten: Double = 0, planned: Double = 0, isLogged: Bool = false, usual: QuickItem? = nil) {
            self.id = id
            self.eaten = eaten
            self.planned = planned
            self.isLogged = isLogged
            self.usual = usual
        }
    }

    /// A priority in the file: the nutrient's name (one a newer build adds is skipped when shown,
    /// never a file that fails to read), the day's value and its goal (for a limit, the maximum).
    public struct FocusItem: Codable, Equatable, Sendable {
        public var nutrient: String
        public var value: Double
        public var goal: Double

        public init(nutrient: Nutrient, value: Double, goal: Double) {
            self.nutrient = nutrient.rawValue
            self.value = value
            self.goal = goal
        }
    }

    /// A priority as the widget shows it.
    public struct FocusValue: Equatable, Sendable {
        public var nutrient: Nutrient
        public var value: Double
        public var goal: Double

        public init(nutrient: Nutrient, value: Double, goal: Double) {
            self.nutrient = nutrient
            self.value = value
            self.goal = goal
        }

        public var fraction: Double { goal > 0 ? value / goal : 0 }
    }

    /// A planned meal on the widget: "Lunch · 12:30" at its time on its diary day.
    public struct PlannedItem: Codable, Equatable, Sendable {
        public var day: String
        public var time: Date
        public var text: String

        public init(day: DayKey, time: Date, text: String) {
            self.day = day.rawValue
            self.time = time
            self.text = text
        }
    }

    /// One widget timeline entry: the snapshot to show from `date` on.
    public struct TimelinePoint: Equatable, Sendable {
        public var date: Date
        public var snapshot: TodaySnapshot
    }

    /// A day's goals and day type (the snapshot's next day).
    public struct Goals: Codable, Equatable, Sendable {
        public var day: String
        public var energyGoal: Double
        public var proteinGoal: Double
        public var carbsGoal: Double
        public var fatGoal: Double
        public var waterGoal: Double
        public var dayTypeID: String?
        public var dayTypeName: String?
        public var dayTypeEmoji: String?

        public init(day: DayKey, targets: DailyTargets, dayType: CoachPlan.DayType? = nil) {
            self.day = day.rawValue
            energyGoal = targets.energy
            proteinGoal = targets.protein
            carbsGoal = targets.carbs
            fatGoal = targets.fat
            waterGoal = targets.water
            dayTypeID = dayType?.id
            dayTypeName = dayType?.name
            dayTypeEmoji = dayType.map(TodaySnapshot.emoji(of:))
        }
    }

    public init(day: String, energy: Double, energyGoal: Double, protein: Double, proteinGoal: Double, carbs: Double,
                carbsGoal: Double, fat: Double, fatGoal: Double, water: Double, waterGoal: Double,
                nextPlanned: String? = nil, energyUnit: String = "kcal", updatedAt: Date = Date()) {
        self.day = day
        self.energy = energy
        self.energyGoal = energyGoal
        self.protein = protein
        self.proteinGoal = proteinGoal
        self.carbs = carbs
        self.carbsGoal = carbsGoal
        self.fat = fat
        self.fatGoal = fatGoal
        self.water = water
        self.waterGoal = waterGoal
        self.nextPlanned = nextPlanned
        self.energyUnit = energyUnit
        self.updatedAt = updatedAt
    }

    public init(progress: DayProgress, nextPlanned: String? = nil, now: Date = Date()) {
        self.init(day: progress.totals.day.rawValue,
                  energy: progress.energyEaten, energyGoal: progress.energyBudget,
                  protein: progress.totals.eaten.protein, proteinGoal: progress.targets.protein,
                  carbs: progress.totals.eaten.carbs, carbsGoal: progress.targets.carbs,
                  fat: progress.totals.eaten.fat, fatGoal: progress.targets.fat,
                  water: progress.totals.water, waterGoal: progress.targets.water,
                  nextPlanned: nextPlanned, updatedAt: now)
    }

    public static let placeholder = TodaySnapshot(day: "2026-01-01", energy: 1240, energyGoal: 2100, protein: 82, proteinGoal: 140,
                                                  carbs: 130, carbsGoal: 230, fat: 41, fatGoal: 70, water: 1250, waterGoal: 2250,
                                                  nextPlanned: "Dinner · 18:30", updatedAt: Date(timeIntervalSince1970: 0))

    /// The priorities with the day's values and goals (the first four).
    public mutating func use(focus nutrients: [Nutrient], progress: DayProgress) {
        focus = nutrients.prefix(4).map { (nutrient: Nutrient) -> FocusItem in
            let value = nutrient == .water ? progress.totals.water : progress.totals.eaten.value(nutrient)
            let goal = nutrient == .energy ? progress.energyBudget : (progress.targets.target(for: nutrient) ?? 0)
            return FocusItem(nutrient: nutrient, value: value, goal: goal)
        }
    }

    /// What the widget shows under the ring, in order (at most `limit`): the priorities without
    /// energy and water (the ring and the water line show those), else protein, carbs and fat –
    /// also for a file of an older build.
    public func focusValues(limit: Int = 3) -> [FocusValue] {
        let chosen: [FocusValue] = (focus ?? []).compactMap { (item: FocusItem) -> FocusValue? in
            guard let nutrient = Nutrient(rawValue: item.nutrient), nutrient != .energy, nutrient != .water else { return nil }
            return FocusValue(nutrient: nutrient, value: item.value, goal: item.goal)
        }
        let values: [FocusValue] = chosen.isEmpty ? [
            FocusValue(nutrient: .protein, value: protein, goal: proteinGoal),
            FocusValue(nutrient: .carbs, value: carbs, goal: carbsGoal),
            FocusValue(nutrient: .fat, value: fat, goal: fatGoal),
        ] : chosen
        return Array(values.prefix(max(0, limit)))
    }

    /// The Lock Screen and watch face line: "P 82/140 · C 130 · F 41" – the first priority with
    /// its goal, the next ones without; letters for the macros, short names for the rest
    /// ("Fiber 15/30 · P 82 · Sugar 40"). `number` formats a value.
    public func focusLine(limit: Int = 3, number: (Double) -> String) -> String {
        focusValues(limit: limit).enumerated().map { (pair: (offset: Int, element: FocusValue)) -> String in
            let item = pair.element
            let label = TodaySnapshot.label(item.nutrient)
            return pair.offset == 0 ? "\(label) \(number(item.value))/\(number(item.goal))" : "\(label) \(number(item.value))"
        }
        .joined(separator: " · ")
    }

    /// "P", "C", "F" for the macros, the short name for the rest.
    public static func label(_ nutrient: Nutrient) -> String {
        switch nutrient {
        case .protein, .carbs, .fat: nutrient.letter
        default: nutrient.shortTitle
        }
    }

    /// The day type of the day (nil clears it); a type without its own emoji gets a fitting one.
    public mutating func use(dayType: CoachPlan.DayType?, isManual: Bool = false) {
        dayTypeID = dayType?.id
        dayTypeName = dayType?.name
        dayTypeEmoji = dayType.map(TodaySnapshot.emoji(of:))
        dayTypeIsManual = dayType == nil ? nil : isManual
    }

    /// The day type's emoji, or a fitting one for its name ("" when none fits).
    public static func emoji(of type: CoachPlan.DayType) -> String {
        type.emoji.isEmpty ? CoachPlan.DayType.suggestedEmoji(for: type.name) : type.emoji
    }

    /// "🏋️ " in front of a number; "" without a day type.
    public var dayTypePrefix: String {
        guard let emoji = dayTypeEmoji, !emoji.isEmpty else { return "" }
        return emoji + " "
    }

    /// An empty day (shown after the day changed until the app writes a new snapshot): the next
    /// day's goals and day type when the snapshot has them, else the same goals without a day type.
    /// The day start and the planned meals stay.
    public func emptied(for day: DayKey) -> TodaySnapshot {
        var snapshot: TodaySnapshot
        if let next = tomorrow, next.day == day.rawValue {
            snapshot = TodaySnapshot(day: day.rawValue, energy: 0, energyGoal: next.energyGoal, protein: 0, proteinGoal: next.proteinGoal,
                                     carbs: 0, carbsGoal: next.carbsGoal, fat: 0, fatGoal: next.fatGoal, water: 0,
                                     waterGoal: next.waterGoal, nextPlanned: nil, energyUnit: energyUnit, updatedAt: updatedAt)
            snapshot.dayTypeID = next.dayTypeID
            snapshot.dayTypeName = next.dayTypeName
            snapshot.dayTypeEmoji = next.dayTypeEmoji
        } else {
            snapshot = TodaySnapshot(day: day.rawValue, energy: 0, energyGoal: energyGoal, protein: 0, proteinGoal: proteinGoal,
                                     carbs: 0, carbsGoal: carbsGoal, fat: 0, fatGoal: fatGoal, water: 0, waterGoal: waterGoal,
                                     nextPlanned: nil, energyUnit: energyUnit, updatedAt: updatedAt)
        }
        snapshot.dayStartHour = dayStartHour
        snapshot.planned = planned
        // The glass stays; the next thing, the planned kcal and the one-tap items were the old
        // day's (the app writes the new day's).
        snapshot.waterGlass = waterGlass
        // The meals stay, with nothing logged yet: the widget still knows the meal of the hour.
        snapshot.mealSlots = mealSlots
        snapshot.loggedMeals = mealSlots == nil ? nil : []
        let day = snapshot
        snapshot.focus = focus.map { (items: [FocusItem]) -> [FocusItem] in items.map { day.emptied($0) } }
        // The widget's nutrients start the day at 0 too; the day that ended joins the week.
        snapshot.nutrients = nutrients.map { (items: [FocusItem]) -> [FocusItem] in items.map { day.emptied($0) } }
        if let newDay = DayKey(day.day) { snapshot.week = shiftedWeek(to: newDay) }
        return snapshot
    }

    /// A priority on an empty day: nothing eaten yet; the macros' and water's goals are this
    /// (new) day's, the others stay.
    private func emptied(_ item: FocusItem) -> FocusItem {
        var empty = item
        empty.value = 0
        switch Nutrient(rawValue: item.nutrient) {
        case .protein?: empty.goal = proteinGoal
        case .carbs?: empty.goal = carbsGoal
        case .fat?: empty.goal = fatGoal
        case .water?: empty.goal = waterGoal
        case .energy?: empty.goal = energyGoal
        default: break
        }
        return empty
    }

    /// The snapshot for `today` – emptied when it is from an earlier day.
    public func current(today: DayKey) -> TodaySnapshot {
        day == today.rawValue ? self : emptied(for: today)
    }

    /// The diary day `now` counts for, with the snapshot's day start.
    public func today(now: Date, calendar: Calendar = .current) -> DayKey {
        DayKey(date: now, calendar: calendar, dayStartHour: dayStartHour ?? 0)
    }

    /// When the diary day after the one `now` counts for starts (the widget's day change).
    public func nextDayStart(after now: Date, calendar: Calendar = .current) -> Date {
        today(now: now, calendar: calendar).adding(days: 1, calendar: calendar)
            .start(dayStartHour: dayStartHour ?? 0, calendar: calendar)
    }

    /// The snapshot as the widget shows it at `now`: its diary day (emptied once that day is over)
    /// and the next planned meal still to come on it.
    public func current(now: Date, calendar: Calendar = .current) -> TodaySnapshot {
        shown(on: today(now: now, calendar: calendar), at: now, including: true)
    }

    /// The widget's timeline from `now`: now, each planned meal's time (the line moves on to the
    /// next one), the next diary day's start (an empty day with its own goals and planned meals),
    /// and that day's planned times. The widget asks again after the last entry.
    public func timeline(now: Date, calendar: Calendar = .current) -> [TimelinePoint] {
        let today = today(now: now, calendar: calendar)
        let change = nextDayStart(after: now, calendar: calendar)
        let nextDay = today.adding(days: 1, calendar: calendar)
        let afterChange = nextDay.adding(days: 1, calendar: calendar).start(dayStartHour: dayStartHour ?? 0, calendar: calendar)
        var points = [TimelinePoint(date: now, snapshot: current(now: now, calendar: calendar))]
        for time in plannedTimes(on: today, after: now, before: change) {
            points.append(TimelinePoint(date: time, snapshot: shown(on: today, at: time)))
        }
        points.append(TimelinePoint(date: change, snapshot: shown(on: nextDay, at: change, including: true)))
        for time in plannedTimes(on: nextDay, after: change, before: afterChange) {
            points.append(TimelinePoint(date: time, snapshot: shown(on: nextDay, at: time)))
        }
        return points
    }

    /// The snapshot for `day` from `date` on, with the next planned meal after that moment (a file
    /// of an older build keeps its one line).
    private func shown(on day: DayKey, at date: Date, including: Bool = false) -> TodaySnapshot {
        var snapshot = current(today: day)
        if planned != nil {
            snapshot.nextPlanned = nextPlannedText(on: day.rawValue, from: date, including: including)
        }
        return snapshot
    }

    /// The first planned meal on `day` at or after (`including`) or after `date`.
    private func nextPlannedText(on day: String, from date: Date, including: Bool) -> String? {
        guard let planned else { return nil }
        return planned.filter { $0.day == day && (including ? $0.time >= date : $0.time > date) }
            .min { $0.time < $1.time }?.text
    }

    /// The distinct planned times on `day` inside (`start`, `end`), at most 8.
    private func plannedTimes(on day: DayKey, after start: Date, before end: Date) -> [Date] {
        let times = (planned ?? []).filter { $0.day == day.rawValue && $0.time > start && $0.time < end }.map(\.time)
        return Array(Set(times).sorted().prefix(8))
    }

    public var remaining: Double { energyGoal - energy }
    public var fraction: Double { energyGoal > 0 ? energy / energyGoal : 0 }

    public func hasSameContent(as other: TodaySnapshot?) -> Bool {
        guard let other else { return false }
        var a = self, b = other
        a.updatedAt = .distantPast
        b.updatedAt = .distantPast
        return a == b
    }
}

/// Which HealthKit quantity type each nutrient is written to (raw HKQuantityTypeIdentifier values),
/// and its unit. Trans fat and alcohol grams have no HealthKit type.
public enum HealthMapping {
    public struct Item: Sendable, Equatable {
        public let nutrient: Nutrient
        public let identifier: String
        /// "kcal", "g", "mg", "mcg"
        public let unit: String
    }

    public static let items: [Item] = [
        Item(nutrient: .energy, identifier: "HKQuantityTypeIdentifierDietaryEnergyConsumed", unit: "kcal"),
        Item(nutrient: .protein, identifier: "HKQuantityTypeIdentifierDietaryProtein", unit: "g"),
        Item(nutrient: .carbs, identifier: "HKQuantityTypeIdentifierDietaryCarbohydrates", unit: "g"),
        Item(nutrient: .fat, identifier: "HKQuantityTypeIdentifierDietaryFatTotal", unit: "g"),
        Item(nutrient: .fiber, identifier: "HKQuantityTypeIdentifierDietaryFiber", unit: "g"),
        Item(nutrient: .sugar, identifier: "HKQuantityTypeIdentifierDietarySugar", unit: "g"),
        Item(nutrient: .saturatedFat, identifier: "HKQuantityTypeIdentifierDietaryFatSaturated", unit: "g"),
        Item(nutrient: .monoFat, identifier: "HKQuantityTypeIdentifierDietaryFatMonounsaturated", unit: "g"),
        Item(nutrient: .polyFat, identifier: "HKQuantityTypeIdentifierDietaryFatPolyunsaturated", unit: "g"),
        Item(nutrient: .cholesterol, identifier: "HKQuantityTypeIdentifierDietaryCholesterol", unit: "mg"),
        Item(nutrient: .sodium, identifier: "HKQuantityTypeIdentifierDietarySodium", unit: "mg"),
        Item(nutrient: .potassium, identifier: "HKQuantityTypeIdentifierDietaryPotassium", unit: "mg"),
        Item(nutrient: .calcium, identifier: "HKQuantityTypeIdentifierDietaryCalcium", unit: "mg"),
        Item(nutrient: .iron, identifier: "HKQuantityTypeIdentifierDietaryIron", unit: "mg"),
        Item(nutrient: .magnesium, identifier: "HKQuantityTypeIdentifierDietaryMagnesium", unit: "mg"),
        Item(nutrient: .zinc, identifier: "HKQuantityTypeIdentifierDietaryZinc", unit: "mg"),
        Item(nutrient: .vitaminA, identifier: "HKQuantityTypeIdentifierDietaryVitaminA", unit: "mcg"),
        Item(nutrient: .vitaminC, identifier: "HKQuantityTypeIdentifierDietaryVitaminC", unit: "mg"),
        Item(nutrient: .vitaminD, identifier: "HKQuantityTypeIdentifierDietaryVitaminD", unit: "mcg"),
        Item(nutrient: .vitaminE, identifier: "HKQuantityTypeIdentifierDietaryVitaminE", unit: "mg"),
        Item(nutrient: .vitaminB12, identifier: "HKQuantityTypeIdentifierDietaryVitaminB12", unit: "mcg"),
        Item(nutrient: .folate, identifier: "HKQuantityTypeIdentifierDietaryFolate", unit: "mcg"),
        Item(nutrient: .caffeine, identifier: "HKQuantityTypeIdentifierDietaryCaffeine", unit: "mg"),
    ]

    public static let waterIdentifier = "HKQuantityTypeIdentifierDietaryWater"

    /// Sync identifier for an entry's food correlation: HealthKit replaces the sample when the
    /// same identifier comes with a higher version, so edits never duplicate.
    public static func syncIdentifier(entry: UUID) -> String { "nina.entry.\(entry.uuidString)" }
    public static func syncIdentifier(water: UUID) -> String { "nina.water.\(water.uuidString)" }
    /// A weigh-in's body-mass sample: the same on every device, so iPhone and iPad never write it twice.
    public static func syncIdentifier(weight: UUID) -> String { syncIdentifier(weightID: weight.uuidString) }
    /// The same from the weigh-in's uuid text (`HealthWeightSync.Item.id`).
    public static func syncIdentifier(weightID: String) -> String { "nina.weight.\(weightID)" }

    /// A version that grows with every edit (seconds since 2001 of the last change).
    public static func syncVersion(modifiedAt: Date) -> Int {
        max(1, Int(modifiedAt.timeIntervalSinceReferenceDate))
    }

    /// The change date an Undo gives a diary entry. One that is not eaten afterwards (planned
    /// again, skipped, in the trash) gets the date it had, so a routine's plan the person hadn't
    /// acted on is untouched again (`PlanSchedule.isUntouched`). One that is eaten and live
    /// afterwards gets `now`: Apple Health may hold the version the undone change wrote, and a
    /// sample with a lower version than Health's is refused there – Health would keep the undone
    /// amounts. So its version only grows (`syncVersion`), and the next sync writes it again.
    public static func changeDateAfterUndo(previous: Date, isEaten: Bool, isTrashed: Bool, now: Date = Date()) -> Date {
        isEaten && !isTrashed ? max(previous, now) : previous
    }
}
