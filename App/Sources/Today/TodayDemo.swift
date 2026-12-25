import Foundation
import SwiftData
import NinaCore

// The Today screenshots (`-Demo -DemoScreen <name>`, made-up demo data only):
// - `today-full`: the full summary card (TodayHeroStyle.prepareDemo sets it before the first draw);
// - `today-end`: the end of the day – water and the day's tools (DayView scrolls there);
// - `today-morning`: a morning with nothing logged yet, so the next meal offers the usual
//   breakfast as one-tap chips;
// Round 9:
// - `today-yesterday`: the owner's case – Today on yesterday with nothing logged: the field at the
//   bottom names the day and the meal ("Yesterday's Breakfast…" next to 📷 🎙 💧 on an iPhone, the
//   whole question "Yesterday's Breakfast – what did you eat?" where it fits), one card with the
//   copy row and the four meals;
// - `today-protein`: no meals ticked under Meals That Count, so every meal with food has its
//   "P x/25 g" pill, Snacks too;
// - `today-scrolled`: Today scrolled to Dinner (TodayView scrolls), the bar stays as it is;
// - `quicklog`, `quicklog-error`, `quicklog-working`: Today on today with Nina's rows
//   (`QuickLog.demo.seedDemo`): the done report, the failed row, the row with the names streaming
//   in and Stop (TodayView scrolls to it).
// Every demo screen runs at one time of day (`AppModel.demoMinutes`): 7:30 for `today-morning`,
// 12:30 for the others, so the next meal and the bar's meal don't change with the CI Mac's clock.
extension AppModel {
    func prepareTodayDemo(_ screen: String) {
        tab = .today
        sidebar = .today
        selectedDay = today
        guard launch.isDemo else { return }
        if ["today-end", "today-morning", "today-scrolled"].contains(screen),
           let rest = store.settings.plan.defaultDayType {
            // The same shots on every weekday: today is the plan's default type (Rest), not Gym
            // (fixed Mon/Wed/Fri) or a picked tennis day, so the list keeps its length (the
            // scroll target is reached) and the Health workout card, offered on a default-type
            // day only, shows.
            store.setDayType(day: today, typeID: rest.id)
            refresh(reason: "demo")
        }
        switch screen {
        case "today-morning":
            // Today's food goes (the days before stay, so the usual meals show).
            clearDemoDay(today)
        case "today-yesterday":
            // Yesterday's food and water go; the day before keeps its log for the copy row.
            let yesterday = today.adding(days: -1)
            clearDemoDay(yesterday)
            selectedDay = yesterday
        case "today-protein":
            // The demo plan lists breakfast, lunch and dinner; without them every meal counts.
            var plan = store.settings.plan
            guard !plan.protein.meals.isEmpty else { return }
            plan.protein.meals = []
            store.updatePlan(plan, on: today)
            refresh(reason: "demo")
        default:
            break
        }
    }

    /// Only the demo store: a day's entries and water go for good.
    private func clearDemoDay(_ day: DayKey) {
        let store = self.store
        let entries = store.entries(on: day)
        let water = store.water(on: day)
        if !entries.isEmpty { store.purge(entries) }
        if !water.isEmpty { store.purge(water) }
    }
}
