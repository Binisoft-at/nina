import Foundation
import Testing
@testable import NinaCore

// Round 7's new widget kinds: the Nutrient widget's words, the Week widget's week and the Quick
// Log widget's list. Made-up numbers only.

private var kindsUTC: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func kindsDay(_ raw: String) -> DayKey { DayKey(raw)! }

/// "34 g" – plain numbers with the unit, as the faces pass them in.
private func grams(_ value: Double) -> String { "\(Int(value.rounded())) g" }
private func plain(_ value: Double) -> String { "\(Int(value.rounded()))" }

@Suite("Nutrient widget")
struct NutrientProgressTextTests {
    @Test func theThreeKindsOfWords() {
        let protein = NutrientProgressText(nutrient: .protein, value: 91, goal: 125)
        #expect(protein.kind == .goal)
        #expect(protein.status(amount: grams) == "34 g to go")
        #expect(NutrientProgressText(nutrient: .protein, value: 130, goal: 125).status(amount: grams) == "✓ 125 g")
        #expect(NutrientProgressText(nutrient: .protein, value: 130, goal: 125).isReached)

        let sugar = NutrientProgressText(nutrient: .sugar, value: 38, goal: 50)
        #expect(sugar.kind == .limit)
        #expect(sugar.status(amount: grams) == "12 g left")
        let over = NutrientProgressText(nutrient: .sugar, value: 55, goal: 50)
        #expect(over.isOver)
        #expect(over.status(amount: grams) == "+5 g over")

        let carbs = NutrientProgressText(nutrient: .carbs, value: 155, goal: 255)
        #expect(carbs.kind == .plain)
        #expect(carbs.status(amount: grams) == "155 g of 255 g")

        let none = NutrientProgressText(nutrient: .fiber, value: 12, goal: 0)
        #expect(!none.hasGoal)
        #expect(none.status(amount: grams) == "No goal set")
        #expect(none.fraction == 0)
    }

    @Test func inlineSpokenAndNames() {
        let protein = NutrientProgressText(nutrient: .protein, value: 96, goal: 125)
        #expect(protein.inline(number: plain, unit: "g") == "Protein 96/125 g")
        #expect(protein.spoken(number: plain, unitName: "grams") == "Protein, 96 of 125 grams, 29 to go")
        #expect(NutrientProgressText(nutrient: .sugar, value: 52, goal: 50).spoken(number: plain, unitName: "grams")
            == "Sugar, 52 of 50 grams, 2 over")
        #expect(NutrientProgressText(nutrient: .fiber, value: 12, goal: 0).inline(number: plain, unit: "g") == "Fiber 12 g")
        #expect(NutrientProgressText.title(of: .sodium) == "Salt")
        #expect(NutrientProgressText.title(of: .carbs) == "Carbs")
        #expect(NutrientProgressText.letters(of: .protein) == "P")
        #expect(NutrientProgressText.letters(of: .sodium) == "Sa")
        #expect(NutrientProgressText.unitName(of: .sodium) == "grams")
        #expect(NutrientProgressText.unitName(of: .caffeine) == "milligrams")
        // Bad numbers never show.
        #expect(NutrientProgressText(nutrient: .protein, value: .nan, goal: -3).value == 0)
    }

    @Test func theSnapshotsValues() {
        var snapshot = TodaySnapshot.placeholder
        // An older file: the macros only.
        #expect(snapshot.value(of: .protein)?.value == 82)
        #expect(snapshot.value(of: .fiber) == nil)
        // The priorities come next, the widget's own list first.
        snapshot.focus = [TodaySnapshot.FocusItem(nutrient: .fiber, value: 15, goal: 30)]
        #expect(snapshot.value(of: .fiber)?.goal == 30)
        snapshot.nutrients = TodaySnapshot.widgetNutrients(value: { $0 == .fiber ? 18 : 1 }, goal: { $0 == .fiber ? 32 : nil })
        #expect(snapshot.value(of: .fiber)?.value == 18)
        #expect(snapshot.value(of: .fiber)?.goal == 32)
        #expect(snapshot.value(of: .sugar)?.goal == 0)
        #expect(snapshot.nutrients?.map(\.nutrient) == WidgetNutrients.offered.map(\.rawValue))
    }

    @Test func aNewDayEmptiesTheNutrients() throws {
        var snapshot = TodaySnapshot.placeholder
        snapshot.day = "2030-05-14"
        snapshot.nutrients = [TodaySnapshot.FocusItem(nutrient: .protein, value: 82, goal: 140),
                              TodaySnapshot.FocusItem(nutrient: .sugar, value: 40, goal: 50)]
        snapshot.tomorrow = TodaySnapshot.Goals(day: kindsDay("2030-05-15"), targets: DailyTargets(energy: 2300, protein: 150, carbs: 260, fat: 70))
        let next = snapshot.emptied(for: kindsDay("2030-05-15"))
        let items = try #require(next.nutrients)
        #expect(items.map(\.value) == [0, 0])
        #expect(items[0].goal == 150)
        #expect(items[1].goal == 50)
    }
}

@Suite("Week widget")
struct WidgetWeekTests {
    /// Wednesday 15 May 2030 with Monday and Tuesday eaten and Friday planned.
    private var snapshot: TodaySnapshot {
        var snapshot = TodaySnapshot(day: "2030-05-15", energy: 900, energyGoal: 2400, protein: 50, proteinGoal: 140, carbs: 100,
                                     carbsGoal: 260, fat: 30, fatGoal: 70, water: 500, waterGoal: 2000)
        snapshot.plannedEnergy = 600
        snapshot.loggedMeals = ["breakfast"]
        snapshot.week = [
            TodaySnapshot.WeekDay(day: kindsDay("2030-05-13"), eaten: 2350, goal: 2400, entries: 9, dayTypeEmoji: "🏋️", dayTypeName: "Gym"),
            TodaySnapshot.WeekDay(day: kindsDay("2030-05-14"), eaten: 2900, goal: 2400, entries: 11),
            TodaySnapshot.WeekDay(day: kindsDay("2030-05-17"), eaten: 0, planned: 700, goal: 2400, entries: 0),
        ]
        return snapshot
    }

    @Test func sevenDaysMondayFirst() throws {
        let week = WidgetWeek(snapshot: snapshot, calendar: kindsUTC)
        #expect(week.isKnown)
        #expect(week.days.map(\.letter) == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(week.days.map(\.tense) == [.past, .past, .today, .ahead, .ahead, .ahead, .ahead])
        let today = try #require(week.day(kindsDay("2030-05-15")))
        #expect(today.eaten == 900 && today.planned == 600 && today.hasEaten)
        #expect(abs(today.plannedFraction - 1500.0 / 2400) < 1e-9)
        #expect(week.days[0].dayTypeEmoji == "🏋️")
        #expect(week.days[4].planned == 700 && !week.days[4].hasEaten)
        #expect(week.days[1].isOver && !week.days[1].isOnTarget)
        #expect(week.days[0].isOnTarget)
        // A finished day's planned beads never show.
        #expect(week.days[0].plannedFraction == 0)
    }

    @Test func theAverageIsOverFinishedDays() {
        let week = WidgetWeek(snapshot: snapshot, calendar: kindsUTC)
        #expect(week.averageEaten == 2625)
        #expect(week.averageGoal == 2400)
        #expect(week.daysOnTarget == 1)
        #expect(week.averageLine(energy: plain) == "Week avg 2625 of 2400 kcal")
        #expect(week.targetLine == "1 of 2 days on target")
        #expect(week.averageTone == .onTarget)
        #expect(week.spoken(energy: plain) == "This week: average 2625 of 2400 kilocalories, 1 of 2 days on target")
        #expect(week.scale == 2900)
    }

    @Test func mondayAndAnOlderFile() {
        var monday = snapshot
        monday.day = "2030-05-13"
        monday.week = []
        let week = WidgetWeek(snapshot: monday, calendar: kindsUTC)
        #expect(week.averageEaten == nil)
        #expect(week.averageLine(energy: plain) == nil)
        #expect(week.targetLine == nil)
        #expect(week.spoken(energy: plain) == "This week: no finished day logged yet")
        var older = snapshot
        older.week = nil
        #expect(!WidgetWeek(snapshot: older, calendar: kindsUTC).isKnown)
    }

    @Test func theDayThatEndedJoinsTheWeek() throws {
        let moved = try #require(snapshot.shiftedWeek(to: kindsDay("2030-05-16"), calendar: kindsUTC))
        #expect(moved.map(\.day) == ["2030-05-13", "2030-05-14", "2030-05-15", "2030-05-17"])
        let ended = try #require(moved.first { $0.day == "2030-05-15" })
        #expect(ended.eaten == 900 && ended.goal == 2400 && ended.entries == 1 && ended.planned == 600)
        // The new day leaves the list (its numbers are the snapshot's own).
        let onFriday = try #require(snapshot.shiftedWeek(to: kindsDay("2030-05-17"), calendar: kindsUTC))
        #expect(!onFriday.contains { $0.day == "2030-05-17" })
        // A new week starts empty.
        #expect(snapshot.shiftedWeek(to: kindsDay("2030-05-20"), calendar: kindsUTC) == [])
        var none = snapshot
        none.week = nil
        #expect(none.shiftedWeek(to: kindsDay("2030-05-16"), calendar: kindsUTC) == nil)
    }

    @Test func aFileWithoutTheNewFieldsReads() throws {
        let file = Data(SnapshotCompatTests.currentBuildFile.utf8)
        let decoder = JSONDecoder()
        let snapshot = try decoder.decode(TodaySnapshot.self, from: file)
        #expect(snapshot.week == nil && snapshot.nutrients == nil)
        var filled = snapshot
        filled.week = self.snapshot.week
        filled.nutrients = [TodaySnapshot.FocusItem(nutrient: .sugar, value: 20, goal: 50)]
        let back = try decoder.decode(TodaySnapshot.self, from: JSONEncoder().encode(filled))
        #expect(back.week == filled.week && back.nutrients == filled.nutrients)
    }
}

@Suite("Quick Log widget")
struct QuickLogListTests {
    private func item(_ id: String, _ source: QuickLogList.Source, saved: Bool = false) -> QuickLogList.Item {
        QuickLogList.Item(id: id, name: id, emoji: "🍎", energy: 100, amount: saved ? nil : "1 piece", isSavedMeal: saved,
                          source: source, canLog: true)
    }

    @Test func favoritesThenSavedMealsThenRecentEachOnce() {
        let list = QuickLogList(favorites: [item("usda:1", .favorite), item("recipe:a", .favorite, saved: true)],
                                savedMeals: [item("recipe:a", .savedMeal, saved: true), item("recipe:b", .savedMeal, saved: true)],
                                recent: [item("usda:1", .recent), item("usda:2", .recent)], updatedAt: Date(timeIntervalSince1970: 0))
        #expect(list.items.map(\.id) == ["usda:1", "recipe:a", "recipe:b", "usda:2"])
        #expect(list.items.map(\.source) == [.favorite, .favorite, .savedMeal, .recent])
        #expect(list.defaultItems(count: 2).map(\.id) == ["usda:1", "recipe:a"])
        #expect(list.item("recipe:b")?.isSavedMeal == true)
        #expect(list.item("gone") == nil)
        let many = QuickLogList(favorites: (0..<50).map { item("usda:\($0)", .favorite) }, savedMeals: [], recent: [],
                                updatedAt: Date())
        #expect(many.items.count == QuickLogList.limit)
    }

    @Test func theMostLoggedFoods() {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let logged = [
            QuickLogList.Logged(ref: "usda:apple", name: "Apple", emoji: "🍎", energy: 95, amount: "1 medium", time: base),
            QuickLogList.Logged(ref: "usda:coffee", name: "Coffee", emoji: "☕️", energy: 5, amount: "1 cup", time: base),
            QuickLogList.Logged(ref: "usda:apple", name: "Apple", emoji: "🍎", energy: 120, amount: "1 large", time: base + 60),
            QuickLogList.Logged(ref: "usda:bread", name: "Bread", emoji: "🍞", energy: 160, amount: "2 slices", time: base + 120),
            QuickLogList.Logged(ref: "", name: "Quick", emoji: "", energy: 300, amount: "", time: base),
        ]
        let items = QuickLogList.mostLogged(logged, limit: 2)
        // Apple twice (at its latest amount), then the newest of the ones logged once.
        #expect(items.map(\.id) == ["usda:apple", "usda:bread"])
        #expect(items[0].amount == "1 large" && items[0].energy == 120)
        #expect(items.allSatisfy { $0.canLog && $0.source == .recent })
    }

    @Test func aFavoriteNotEatenLatelyOnlyOpensNina() {
        let fresh = QuickLogList.food(ref: "usda:1", name: "Skyr", emoji: "🥛", latest: nil, source: .favorite)
        #expect(!fresh.canLog && fresh.energy == nil)
        let eaten = QuickLogList.food(ref: "usda:1", name: "Skyr", emoji: "🥛",
                                      latest: QuickLogList.Logged(ref: "usda:1", name: "Skyr", emoji: "🥛", energy: 130, amount: "200 g",
                                                                  time: Date()), source: .favorite)
        #expect(eaten.canLog && eaten.amount == "200 g")
        // A food without an amount can't be logged in one tap.
        let noAmount = QuickLogList.Item(id: "usda:2", name: "X", emoji: "", energy: 10, source: .recent, canLog: true)
        #expect(!noAmount.canLog)
    }

    @Test func aTileAsTheWidgetLogsIt() throws {
        let shake = try #require(QuickLogList.placeholder.items.first)
        let quick = shake.quickItem(meal: "snack")
        #expect(quick.id == shake.id && quick.energy == 180 && quick.isSavedMeal && quick.meal == "snack")
        #expect(quick.link == NinaLink.log(item: shake.id, meal: "snack").string)
        let list = QuickLogList.placeholder
        let back = try JSONDecoder().decode(QuickLogList.self, from: JSONEncoder().encode(list))
        #expect(back == list)
        var changed = list
        changed.updatedAt = Date()
        #expect(changed.hasSameContent(as: list))
        #expect(!list.hasSameContent(as: nil))
    }

    @Test func theNewKindsAreDistinctAndReloadWithToday() {
        let kinds = [WidgetKinds.today, WidgetKinds.water, WidgetKinds.coach, WidgetKinds.nutrient, WidgetKinds.week,
                     WidgetKinds.quickLog, WidgetKinds.log, WidgetKinds.waterControl, WidgetKinds.checkControl,
                     WidgetKinds.favoriteControl]
        #expect(Set(kinds).count == kinds.count)
        // The watch's Log launcher follows the meal of the hour and what's logged.
        #expect(WidgetKinds.todayData.contains(WidgetKinds.log))
        // The controls reload with their own files (coach.json, quick-items.json).
        #expect(!WidgetKinds.todayControls.contains(WidgetKinds.checkControl))
        #expect(!WidgetKinds.todayControls.contains(WidgetKinds.favoriteControl))
    }
}
