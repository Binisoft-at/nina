import Foundation

/// Round 9: the day Today shows when Nina comes back to the front. After 10 minutes away, or on a
/// new diary day, Today goes back to today – the bar names the day either way. A link or a reminder
/// that picked a day after Nina went to the background still wins.
public enum ReturnDay {
    /// Away this long (or longer) → today.
    public static let resetAfter: TimeInterval = 600

    /// The day Today should show after becoming active. `previousToday`: `today` before `rollDay`.
    /// `backgroundedAt` nil (never left, e.g. Control Center) → keep. `chosenAt` later than
    /// `backgroundedAt` (a link or reminder picked a day after leaving) → keep. A new diary day → today.
    /// Away ≥ `resetAfter` → today. Else keep.
    public static func day(selected: DayKey, previousToday: DayKey, today: DayKey, backgroundedAt: Date?,
                           chosenAt: Date?, now: Date, resetAfter: TimeInterval = ReturnDay.resetAfter) -> DayKey {
        guard let backgroundedAt else { return selected }
        if let chosenAt, chosenAt > backgroundedAt { return selected }
        if today != previousToday { return today }
        if now.timeIntervalSince(backgroundedAt) >= resetAfter { return today }
        return selected
    }
}
