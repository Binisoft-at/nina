import Foundation
import NinaCore

// The watch's demo screens for CI screenshots (`-Demo -DemoScreen <name>[:aod|:ax|:workout]`,
// NinaCore `WatchDemoScreen`): the page is chosen at launch (`WatchModel.init`), the screen pushed
// over it once the coach is loaded, the dimmed and large-text looks by `WatchDemoLook`. Only with
// the demo store, whose numbers are made up.

extension WatchModel {
    /// `log:ax`: the Log page opens scrolled to its first food row (WatchLogPage) – at that text
    /// size the Planned card fills the screen, and the shot is for the rows' large-text lines.
    var demoScrollsLogToFoods: Bool {
        guard let demo else { return false }
        return demo.name == .log && demo.largeText
    }

    /// Pushes the demo's screen once, after the first load of the coach.
    func applyDemoRouteOnce() {
        guard let demo, !demoApplied else { return }
        demoApplied = true
        if demo.showsWorkout, let workout = demoWorkoutSuggestion() {
            demoWorkout = workout
            updateNextUp()
        }
        switch demo.name {
        case .today, .log, .coach:
            break
        case .daytype:
            if coach?.chip != nil { route = .dayType }
        case .weighin:
            if coach != nil { route = .weighIn }
        case .measure:
            let sites = coach.flatMap { (data: WatchCoachData) -> [BodySite]? in
                for tile in data.tiles {
                    if case .measure(let due)? = WatchCoach.act(for: tile) { return due }
                }
                return nil
            }
            openMeasure(sites ?? [.waist])
        case .confirm:
            route = .confirm(WatchDemoScreen.dictation, meal: store.suggestedMeal(now: clock()).id)
        case .quick:
            route = .quickCalories(meal: store.suggestedMeal(now: clock()).id)
        case .amount:
            let meal = store.suggestedMeal(now: clock()).id
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.prepareLibrary()
                guard let library = self.library else { return }
                if let record = library.search(WatchDemoScreen.amountFood, limit: 1).first ?? library.recents(limit: 1).first {
                    self.route = .amount(record, meal: meal)
                }
            }
        }
    }

    /// A made-up workout for `today:workout`: a day type other than today's (the demo plan's days
    /// follow the weekday, and CI takes the shot on any day), one that lists workouts first – tennis
    /// in the demo plan.
    private func demoWorkoutSuggestion() -> WatchSnapshotRelay.PhoneCoach.Workout? {
        let plan = settings.plan
        let current = coach?.chip?.id
        let others = plan.dayTypes.filter { $0.schedule != .default && $0.id != current }
        guard let type = others.first(where: { !$0.workouts.isEmpty }) ?? others.first else { return nil }
        let emoji = type.emoji.isEmpty ? CoachPlan.DayType.suggestedEmoji(for: type.name) : type.emoji
        let energy = coach?.chip?.options.first { $0.id == type.id }?.energy ?? settings.targets(for: homeDay).energy
        return WatchSnapshotRelay.PhoneCoach.Workout(day: homeDay.rawValue, typeID: type.id, typeName: type.name, emoji: emoji,
                                                     activity: type.workouts.first ?? type.name.lowercased(), energy: energy)
    }
}
