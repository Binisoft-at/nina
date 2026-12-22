import Foundation
import SwiftData
import NinaCore

// The coach widget's snapshot from the store (round 7: moved here from the app's CoachWidgetFeed so
// the watch builds its own complications from the same code). The iPhone adds the live Apple
// Health weigh-ins; the watch reads no Health data and takes the iPhone's status line instead
// while it is at least as fresh (`WatchSnapshotRelay.coachView`). The file stays on the device
// (`WidgetBridge.publishCoach`: excluded from backups) – the trend line may hold Health weigh-ins.

extension NinaStore {
    /// The snapshot's plain values: today's and tomorrow's targets as Today shows them, the
    /// measuring schedule, the morning weight signal (typed and `health` weigh-ins), the saved
    /// check-ins and the last four weeks of daily averages for the trend line.
    func coachSnapshotInput(health: [WeightSignal.Reading], now: Date = Date()) -> CoachSnapshot.Input {
        let settings = self.settings
        let calendar = self.calendar
        let plan = settings.plan
        let today = settings.today(now: now, calendar: calendar)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let signal = weightSignal(adding: health, settings: settings)
        let checkpoint = plan.isSetUp ? signal.checkpointCrossing(in: plan, through: today) : nil
        var input = CoachSnapshot.Input(plan: plan, today: today, now: now, calendar: calendar)
        input.dayStartHour = settings.dayStartHour
        input.dayTypeMarks = settings.dayTypeMarks
        input.checkStates = plan.isSetUp ? checkStates(on: today) : [:]
        input.mealSlots = settings.meals
        input.energyToday = settings.targets(for: today, calendar: calendar).energy
        input.energyTomorrow = settings.targets(for: tomorrow, calendar: calendar).energy
        input.schedule = bodySchedule(plan: plan, checkpoint: checkpoint)
        input.hasMorningWeighIn = signal.morning(on: today) != nil
        input.summary = signal.summary(on: today, plan: plan)
        input.checkIns = plan.isSetUp ? checkIns() : []
        if plan.isSetUp {
            let first = today.adding(days: -(CoachSnapshot.trendDays - 1), calendar: calendar)
            input.trend = signal.averages(from: first, through: today)
        }
        return input
    }

    /// The watch's coach snapshot for its complications: its own plan, checks and typed weigh-ins,
    /// with the iPhone's status line (Health weigh-ins included) while that is at least as fresh,
    /// and no "Weigh in" once the iPhone saw this morning's weigh-in in Apple Health. `phone`: the
    /// iPhone's last coach part (`WatchPhoneLink.phoneCoach`).
    func watchCoachSnapshot(phone: WatchSnapshotRelay.PhoneCoach?, now: Date = Date()) -> CoachSnapshot {
        let input = coachSnapshotInput(health: [], now: now)
        var snapshot = CoachSnapshot(input)
        guard input.plan.isSetUp else { return snapshot }
        let today = input.today
        let signal = weightSignal(settings: settings)
        let mornings = signal.morningCount(from: today.adding(days: -6, calendar: calendar), through: today)
        let own = input.summary.flatMap { (summary: WeightSignal.Summary) -> WatchCoach.Status? in
            WatchCoach.status(summary: summary, plan: input.plan, checkIns: input.checkIns, calendar: calendar)
        }
        let view = WatchSnapshotRelay.coachView(own: own, watchFreshness: watchLinkCoachFreshness(), typedMornings: mornings,
                                                phone: phone, watchToday: today.rawValue)
        if view.hidesWeighIn { snapshot = snapshot.weighedIn(on: today) }
        if view.isFromPhone, let status = view.status { snapshot = snapshot.usingPhoneStatus(status) }
        return snapshot
    }
}
