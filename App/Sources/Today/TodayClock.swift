import Foundation
import NinaCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// One clock for Today and the iPhone's bottom bar (round 7): instead of each view waking every
/// five minutes, the app wakes once at the next moment something time-bound can change – the
/// morning weigh-in cutoff, the meal of the hour, a check's time, planned food coming due, the
/// day start (NinaCore `CoachClock`) – and at most every 30 minutes. Views key their work on
/// `tick` (`AppModel.clockTick`). A clock or time-zone change, waking the Mac and coming back to
/// the app tick at once. The watch has its own (WatchModel).
@MainActor
@Observable
final class TodayClock {
    /// Grows at each moment; views that show time-bound parts reload on it.
    private(set) var tick = 0
    /// When the clock last ticked.
    private(set) var now = Date()

    @ObservationIgnored private var input = CoachClock.Input()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var started = false

    /// Starts the clock and listens for clock, time-zone and wake changes.
    func start(_ input: CoachClock.Input) {
        self.input = input
        guard !started else { return }
        started = true
        let center = NotificationCenter.default
        var names: [Notification.Name] = [.NSSystemClockDidChange, .NSSystemTimeZoneDidChange]
        #if os(iOS)
        names.append(UIApplication.significantTimeChangeNotification)
        #elseif os(macOS)
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                                           queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fire() }
        })
        #endif
        for name in names {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.fire() }
            })
        }
        schedule()
    }

    /// New settings, plan or planned food: the next moment is worked out again (no tick).
    func update(_ input: CoachClock.Input) {
        guard input != self.input else { return }
        self.input = input
        if started { schedule() }
    }

    /// Ticks now (the app came back, the clock changed) and waits for the next moment.
    func fire() {
        now = Date()
        tick += 1
        schedule()
    }

    /// The next moment after now (`CoachClock.nextChange`).
    var nextChange: Date {
        CoachClock.nextChange(after: Date(), input)
    }

    private func schedule() {
        task?.cancel()
        let wait = max(1, nextChange.timeIntervalSinceNow + 1)
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.fire()
        }
    }
}

extension AppModel {
    /// Today's clock tick (`TodayClock.tick`): time-bound parts of Today and the bottom bar
    /// reload on it.
    var clockTick: Int { clock.tick }

    /// What the clock waits for: the plan's weigh-in cutoff and check times, the meals, the day
    /// start and today's planned food.
    func clockInput() -> CoachClock.Input {
        let planned = store.entries(on: today).filter(\.isPlanned).map { ClockTime.minutes(of: $0.time, calendar: store.calendar) }
        return CoachClock.Input(plan: settings.plan, day: today, meals: settings.meals, dayStartHour: settings.dayStartHour,
                                plannedTimes: planned)
    }
}
