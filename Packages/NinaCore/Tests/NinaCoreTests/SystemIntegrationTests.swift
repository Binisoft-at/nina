import Foundation
import Testing
@testable import NinaCore

// Round 7, Apple's system features: the workout notification, the Home Screen quick actions,
// Siri's day answers and Spotlight's foods. Made-up foods and numbers.

@Suite("Workout notification")
struct WorkoutNudgeTests {
    let day = DayKey(year: 2030, month: 1, day: 7)

    var tennis: WorkoutSuggestion {
        WorkoutSuggestion(day: day, typeID: "tennis", typeName: "Tennis", emoji: "🎾", activity: "tennis", energy: 2600)
    }

    @Test func idsAndKeys() {
        let key = tennis.key
        #expect(key == "workout.2030-01-07.tennis")
        #expect(WorkoutNudge.id(key: key) == "nina.workout.workout.2030-01-07.tennis")
        #expect(WorkoutNudge.key(id: WorkoutNudge.id(key: key)) == key)
        #expect(WorkoutNudge.key(id: "nina.water.2030-01-07.1015") == nil)
        #expect(WorkoutNudge.key(id: "nina.workout.") == nil)
        #expect(WorkoutNudge.day(key: key) == day)
        #expect(WorkoutNudge.day(key: "other") == nil)
        #expect(WorkoutNudge.category(typeID: "tennis") == "nina.workout.tennis")
        // Make It Tennis is the coach's day-type button.
        #expect(CoachReminders.command(action: WorkoutNudge.makeItAction(typeID: "tennis")) == .dayType("tennis"))
        #expect(CoachReminders.command(action: WorkoutNudge.notNowAction) == nil)
    }

    @Test func onceOnThisDevice() {
        let key = tennis.key
        #expect(WorkoutNudge.shouldNotify(key: key, notified: [:]))
        #expect(!WorkoutNudge.shouldNotify(key: key, notified: [key: Date()]))
        #expect(!WorkoutNudge.shouldNotify(key: key, notified: [:], dismissed: [key]))
    }

    @Test func quietHoursWaitForTheMorning() {
        #expect(WorkoutNudge.delivery(nowMinutes: 18 * 60) == nil)
        #expect(WorkoutNudge.delivery(nowMinutes: 7 * 60) == nil)
        let late = WorkoutNudge.delivery(nowMinutes: 22 * 60 + 15)
        #expect(late?.minutes == 7 * 60)
        #expect(late?.nextDay == true)
        let early = WorkoutNudge.delivery(nowMinutes: 5 * 60)
        #expect(early?.minutes == 7 * 60)
        #expect(early?.nextDay == false)
    }

    @Test func prunesAfterAWeek() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let kept = WorkoutNudge.pruned(["new": now.addingTimeInterval(-86_400), "old": now.addingTimeInterval(-8 * 86_400)], now: now)
        #expect(Array(kept.keys) == ["new"])
    }

    @Test func standsUntilAnswered() {
        let key = tennis.key
        #expect(WorkoutNudge.stands(key: key, today: day, followsDefault: true))
        #expect(!WorkoutNudge.stands(key: key, today: day, followsDefault: false))
        #expect(!WorkoutNudge.stands(key: key, today: day.adding(days: 1), followsDefault: true))
        #expect(!WorkoutNudge.stands(key: key, today: day, followsDefault: true, dismissed: [key]))
    }

    @Test func texts() {
        #expect(WorkoutNudge.title(tennis) == "🎾 Tennis workout found")
        let energy: (Double) -> String = { DisplayNumber.grouped($0) + " kcal" }
        #expect(WorkoutNudge.body(tennis, current: 2200, energy: energy)
                == "Make today a tennis day? 2,600 kcal instead of 2,200 kcal – today's targets follow it.")
        #expect(WorkoutNudge.body(tennis, current: 2600, energy: energy) == "Make today a tennis day? Today's targets follow it.")
        #expect(WorkoutNudge.actionTitle(typeName: "Tennis") == "Make It Tennis")
        #expect(WorkoutNudge.actionTitle(typeName: " ") == "Make It a Workout Day")
    }
}

@Suite("Home Screen quick actions")
struct QuickActionPlanTests {
    let oats = NextUp.Usual(item: "recipe:6F2C1E0A-0000-4000-8000-000000000001", name: "Overnight Oats", emoji: "🥣",
                            energy: 420, isSavedMeal: true)

    @Test func usualAndWeighIn() {
        let items = QuickActionPlan.items(meal: .breakfast, usual: oats, glass: 250, weighInDue: true)
        #expect(items.count == 4)
        #expect(items.map(\.type) == ["log", "usual", "water", "weigh"])
        #expect(items[0].subtitle == "Breakfast now")
        #expect(items[0].link == .add(meal: nil, day: nil, text: nil))
        #expect(items[1].title == "Log Overnight Oats")
        #expect(items[1].subtitle == "Your usual breakfast · 420 kcal")
        #expect(items[1].link == .savedMeal(id: "6F2C1E0A-0000-4000-8000-000000000001", meal: "breakfast"))
        #expect(items[2].subtitle == "250 ml")
        #expect(items[2].link == .water(ml: nil))
        #expect(items[3].link == .weigh(value: nil, check: false))
    }

    @Test func withoutAUsualOrAWeighIn() {
        let items = QuickActionPlan.items(meal: .dinner, usual: nil, glass: 0, weighInDue: false)
        #expect(items.map(\.type) == ["log", "search", "water", "quick"])
        #expect(items[1].link == .search)
        #expect(items[2].subtitle == nil)
        #expect(items[3].link == .quick)
    }

    @Test func aFoodsUsualShowsItsAmount() {
        let skyr = NextUp.Usual(item: "usda:01293", name: "Skyr", emoji: "🥛", energy: 95, isSavedMeal: false, amount: "150 g")
        let items = QuickActionPlan.items(meal: .snack, usual: skyr, glass: 300, weighInDue: false)
        #expect(items[1].title == "Log Skyr")
        #expect(items[1].subtitle == "Your usual snacks · 150 g · 95 kcal")
        #expect(items[1].link == .log(item: "usda:01293", meal: "snack"))
        #expect(items[1].symbol == "plus.circle")
        #expect(items.count <= QuickActionPlan.maximum)
    }

    @Test func everyLinkOpens() {
        for item in QuickActionPlan.items(meal: .lunch, usual: oats, glass: 250, weighInDue: true)
            + QuickActionPlan.items(meal: .lunch, usual: nil, glass: 250, weighInDue: false) {
            #expect(NinaLink.parse(item.link.url) == item.link)
        }
    }
}

@Suite("Siri's day answers")
struct DayAnswerTests {
    @Test func caloriesLeft() {
        let text = DayAnswer.caloriesLeft(remaining: 890, dayType: "Rest", protein: 96, proteinGoal: 125, water: 1300, waterGoal: 2400)
        #expect(text == "890 kcal left today (Rest day). Protein 96 of 125 g, water 1.3 of 2.4 l.")
        let over = DayAnswer.caloriesLeft(remaining: -120, dayType: nil, protein: 40, proteinGoal: 100, water: 0, waterGoal: 0)
        #expect(over == "120 kcal over today. Protein 40 of 100 g.")
        let typed = DayAnswer.caloriesLeft(remaining: 0, dayType: "Gym day", protein: 0, proteinGoal: 0, water: 0, waterGoal: 2000)
        #expect(typed == "0 kcal left today (Gym day). Protein 0 of 0 g, water 0.0 of 2.0 l.")
    }

    @Test func theDay() {
        let meals = [DayAnswer.Meal(name: "Breakfast", energy: 420), DayAnswer.Meal(name: "Lunch", energy: 640),
                     DayAnswer.Meal(name: "Dinner", energy: 0), DayAnswer.Meal(name: "Snacks", energy: 200)]
        #expect(DayAnswer.day(dayName: "Today", eaten: 1260, goal: 2150, meals: meals, protein: 96)
                == "Today: 1,260 of 2,150 kcal – breakfast 420, lunch 640, snacks 200. Protein 96 g.")
        #expect(DayAnswer.day(dayName: "Yesterday", eaten: 0, goal: 2150, meals: [], protein: 0)
                == "Yesterday: 0 of 2,150 kcal – nothing logged yet. Protein 0 g.")
        #expect(DayAnswer.mealsText(meals) == "Breakfast 420 · Lunch 640 · Snacks 200")
    }
}

@Suite("Foods in Spotlight")
struct SpotlightFoodsTests {
    let skyr = FoodRecord(ref: FoodRef("usda:01293"), name: "Skyr", nameDE: "Skyr Natur", brand: "Made-up Dairy", category: .dairy,
                          unit: .gram, nutrients: NutrientValues([.energy: 63, .protein: 11]), aliases: ["Isländischer Joghurt", "skyr"])
    let mealID = UUID(uuidString: "6F2C1E0A-0000-4000-8000-000000000002")!

    @Test func aFood() {
        let item = SpotlightFoods.item(skyr, language: .english)
        #expect(item.id == "usda:01293")
        #expect(item.title == "Skyr")
        #expect(item.subtitle == "63 kcal per 100 g · Milk & Yogurt")
        // The other language's name, the aliases and the brand – not the title again.
        #expect(item.synonyms == ["Skyr Natur", "Isländischer Joghurt", "Made-up Dairy"])
        #expect(item.emoji == "🥛")
        #expect(!item.isSavedMeal)
        let german = SpotlightFoods.item(skyr, language: .german, emoji: "🥣")
        #expect(german.title == "Skyr Natur")
        #expect(german.synonyms.first == "Skyr")
        #expect(german.emoji == "🥣")
    }

    @Test func aSavedMeal() {
        let meal = FoodRecord(ref: .recipe(mealID), recordID: mealID, name: "Usual breakfast", category: .dishes, unit: .serving,
                              nutrients: NutrientValues([.energy: 420]), source: .recipe)
        #expect(SpotlightFoods.isSavedMeal(meal))
        let item = SpotlightFoods.item(meal, language: .english)
        #expect(item.subtitle == "420 kcal · saved meal")
        #expect(item.isSavedMeal)
    }

    @Test func fingerprintFollowsWhatShows() {
        let items = [SpotlightFoods.item(skyr, language: .english)]
        let same = SpotlightFoods.fingerprint(items)
        #expect(same == SpotlightFoods.fingerprint(items))
        #expect(same.hasPrefix("1-"))
        var renamed = items
        renamed[0].title = "Skyr plain"
        #expect(SpotlightFoods.fingerprint(renamed) != same)
        #expect(SpotlightFoods.fingerprint([]) != same)
        // The order doesn't matter.
        let two = items + [SpotlightFoods.Item(id: "food:x", title: "Topfen", subtitle: "")]
        #expect(SpotlightFoods.fingerprint(two) == SpotlightFoods.fingerprint(two.reversed()))
    }
}

@Suite("Siri tips")
struct SiriTipRuleTests {
    @Test func showsAfterThreeTimesUntilClosed() {
        #expect(!SiriTipRule.shows(count: 0, done: false))
        #expect(!SiriTipRule.shows(count: 2, done: false))
        #expect(SiriTipRule.shows(count: 3, done: false))
        #expect(!SiriTipRule.shows(count: 3, done: true))
    }

    @Test func countStopsAtTheThreshold() {
        #expect(SiriTipRule.counted(0) == 1)
        #expect(SiriTipRule.counted(2) == 3)
        #expect(SiriTipRule.counted(3) == 3)
        #expect(SiriTipRule.counted(-4) == 1)
    }

    @Test func keysPerKind() {
        let keys = SiriTipRule.Kind.allCases.map(SiriTipRule.countKey) + SiriTipRule.Kind.allCases.map(SiriTipRule.doneKey)
        #expect(Set(keys).count == keys.count)
        #expect(SiriTipRule.countKey(.water) == "nina.siriTip.water.count")
    }
}
