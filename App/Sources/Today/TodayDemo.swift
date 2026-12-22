import Foundation
import SwiftData
import NinaCore

// The round 7 Today screenshots (`-Demo -DemoScreen <name>`, made-up demo data only):
// - `today-full`: the full summary card (TodayHeroStyle.prepareDemo sets it before the first draw);
// - `today-end`: the end of the day – water and the day's tools (DayView scrolls there);
// - `today-morning`: a morning with nothing logged yet, so the empty meals offer the usual
//   breakfast and lunch as one-tap chips.
extension AppModel {
    func prepareTodayDemo(_ screen: String) {
        tab = .today
        sidebar = .today
        selectedDay = today
        guard screen == "today-morning", launch.isDemo else { return }
        // Only the demo store: today's food goes (the days before stay, so the usual meals show).
        let entries = store.entries(on: today)
        let water = store.water(on: today)
        if !entries.isEmpty { store.purge(entries) }
        if !water.isEmpty { store.purge(water) }
    }
}
