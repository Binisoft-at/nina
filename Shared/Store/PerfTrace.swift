import Foundation
import os
import BinisoftKit
import NinaCore

/// Measuring on the device – there's no Mac and no Instruments in the loop, so the phone records
/// what things cost. Two outputs:
/// - signposts (subsystem: the app, category "perf") for Instruments, when one is attached;
/// - one App Log line per *wave* – a save, a remote change or a launch and everything it starts,
///   until `quiet` seconds pass with nothing measured – in category "perf", at debug level (also in
///   release builds, so testers can copy it from Settings → App Log):
///   `save → 3× refresh 162 ms, todaySnapshot 21 ms, coachContext 48 ms · 84 fetches · 231 ms main, 310 ms background`.
///
/// Cheap when nobody looks: a signpost that isn't recorded costs next to nothing, and the
/// accumulator is a few additions under a lock. App and watch (Shared/Store); not the widgets.
enum PerfTrace {
    static let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "at.binisoft.nina", category: "perf")
    /// A wave ends after this long without a measured interval.
    static let quiet: TimeInterval = 2

    // MARK: Measuring

    /// Runs `body` as the interval `name` (a signpost and the wave's total for `name`).
    /// `PerfTrace.measure("refresh") { … }`
    @discardableResult
    static func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
        let interval = begin(name)
        defer { end(interval) }
        return try body()
    }

    /// An interval that ends somewhere else (an async load, a completion handler).
    struct Interval {
        fileprivate let name: StaticString
        fileprivate let state: OSSignpostIntervalState
        fileprivate let start: UInt64
        fileprivate let onMain: Bool
        fileprivate let outermost: Bool
    }

    /// Starts the interval `name`; hand the result to `end(_:)` exactly once.
    static func begin(_ name: StaticString) -> Interval {
        let onMain = Thread.isMainThread
        let outermost = wave.open(onMain: onMain)
        return Interval(name: name, state: signposter.beginInterval(name), start: DispatchTime.now().uptimeNanoseconds,
                        onMain: onMain, outermost: outermost)
    }

    /// Ends an interval from `begin(_:)` and adds its time to the wave.
    static func end(_ interval: Interval) {
        signposter.endInterval(interval.name, interval.state)
        let elapsed = DispatchTime.now().uptimeNanoseconds &- interval.start
        wave.add("\(interval.name)", nanoseconds: elapsed, onMain: interval.onMain, outermost: interval.outermost)
        scheduleSummary()
    }

    /// Counts a store fetch (NinaStore's reading helpers).
    static func countFetch(_ count: Int = 1) {
        wave.countFetch(count)
    }

    /// What started the wave ("save", "remote", "launch"); the first cause of a wave names it.
    static func note(_ cause: String) {
        wave.note(cause)
        scheduleSummary()
    }

    // MARK: The wave

    private static let wave = Wave()

    /// One pending summary at a time: it looks again when it fires and waits on while the wave goes on.
    private static func scheduleSummary() {
        guard wave.claimSchedule() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + quiet) { summarizeWhenQuiet() }
    }

    private static func summarizeWhenQuiet() {
        let wait = wave.remainingQuiet(quiet)
        if wait > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { summarizeWhenQuiet() }
            return
        }
        if let line = wave.finish() {
            AppLog.debug(line, category: "perf")
        }
    }

    /// The wave's totals (NinaCore `PerfWave`) behind a lock: the library builds off the main
    /// thread. Intervals inside another one on the main thread don't add to its total twice.
    private final class Wave: @unchecked Sendable {
        private let lock = NSLock()
        private var totals = PerfWave()
        private var mainDepth = 0
        private var lastActivity = Date.distantPast
        private var scheduled = false

        /// Opens a main-thread interval; true for the outermost one.
        func open(onMain: Bool) -> Bool {
            guard onMain else { return true }
            lock.lock()
            defer { lock.unlock() }
            mainDepth += 1
            return mainDepth == 1
        }

        func add(_ name: String, nanoseconds: UInt64, onMain: Bool, outermost: Bool) {
            lock.lock()
            defer { lock.unlock() }
            if onMain { mainDepth = max(0, mainDepth - 1) }
            totals.add(name, nanoseconds: nanoseconds, onMain: onMain, outermost: outermost)
            lastActivity = Date()
        }

        func countFetch(_ count: Int) {
            lock.lock()
            totals.countFetch(count)
            lock.unlock()
        }

        func note(_ text: String) {
            lock.lock()
            totals.note(text)
            lastActivity = Date()
            lock.unlock()
        }

        /// True when no summary is pending (the caller schedules one).
        func claimSchedule() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !scheduled else { return false }
            scheduled = true
            return true
        }

        func remainingQuiet(_ quiet: TimeInterval) -> TimeInterval {
            lock.lock()
            defer { lock.unlock() }
            return quiet - Date().timeIntervalSince(lastActivity)
        }

        /// The wave's line, and a fresh wave; nil when nothing was measured.
        func finish() -> String? {
            lock.lock()
            defer { lock.unlock() }
            scheduled = false
            let line = totals.line
            totals = PerfWave()
            return line
        }
    }
}
