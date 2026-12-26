import Foundation
import NinaCore
#if os(iOS)
import UIKit
#endif

// Round 10, "Nina calls you" (docs/CALL.md): what a check-in reads from the diary – the meals with
// something eaten or skipped, the kcal and protein eaten, and the plan's targets. Never Apple
// Health: no activity bonus, no workouts, no weight. The notifications (Notifications+Call.swift)
// and the check-in screen read the same numbers.

@MainActor
enum CallDiaryReads {
    /// This device: iPhone or iPad can talk; the Mac (and the watch, which has its own app) can't.
    static var device: CallDevice {
        #if os(iOS)
        return CallDeviceIdiom.isPad ? .pad : .phone
        #else
        return .mac
        #endif
    }

    /// This device's check-in settings (device-only, never synced).
    static func settings(_ defaults: UserDefaults = .standard) -> CallSettings {
        CallSettings(reading: { defaults.object(forKey: $0) })
    }

    static func save(_ settings: CallSettings, _ defaults: UserDefaults = .standard) {
        for (key, value) in settings.stored {
            if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
    }

    /// The entries of a day, as a check-in sees them.
    static func entries(_ store: NinaStore, on day: DayKey) -> [CallDiary.Entry] {
        store.entries(on: day).map { entry in
            let values = entry.values
            return CallDiary.Entry(meal: entry.meal, status: EntryStatus(rawValue: entry.status) ?? .eaten, energy: values.energy,
                                   protein: values.protein, name: entry.name)
        }
    }

    /// The days a ring is planned for (`CallPlan.windowDays` from `today`).
    static func days(_ store: NinaStore, settings: NinaSettings, from today: DayKey) -> [DayKey: CallPlan.Day] {
        var days: [DayKey: CallPlan.Day] = [:]
        for offset in 0..<CallPlan.windowDays {
            let day = today.adding(days: offset, calendar: store.calendar)
            let goal = settings.targets(for: day, calendar: store.calendar).energy
            days[day] = CallDiary.day(day, entries: entries(store, on: day), energyGoal: goal)
        }
        return days
    }

    /// The facts of a day for Nina's opening line.
    static func facts(_ store: NinaStore, settings: NinaSettings, day: DayKey) -> CallScript.DayFacts {
        let targets = settings.targets(for: day, calendar: store.calendar)
        return CallDiary.facts(entries(store, on: day), energyGoal: targets.energy, proteinGoal: targets.protein)
    }

    /// What Nina's opening line is made from, at `now`.
    static func scriptInput(_ store: NinaStore, settings: NinaSettings, language: CallLanguage, today: DayKey,
                            now: Date) -> CallScript.Input {
        let yesterday = today.adding(days: -1, calendar: store.calendar)
        return CallScript.Input(language: language, meals: settings.meals, minutes: ClockTime.minutes(of: now, calendar: store.calendar),
                                dayStartHour: settings.dayStartHour, today: facts(store, settings: settings, day: today),
                                yesterday: facts(store, settings: settings, day: yesterday))
    }

    /// The days of a coach pause in the window (no check-in rings then).
    static func paused(_ settings: NinaSettings, from today: DayKey, calendar: Calendar) -> Set<DayKey> {
        let plan = settings.plan
        guard plan.isSetUp else { return [] }
        return Set((0..<CallPlan.windowDays).map { today.adding(days: $0, calendar: calendar) }.filter { plan.isPaused(on: $0) })
    }
}

#if os(iOS)
enum CallDeviceIdiom {
    @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
}
#endif
