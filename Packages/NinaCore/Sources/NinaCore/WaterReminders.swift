import Foundation

/// Water reminders that only come while you are behind (Settings → Reminders → Water, this device
/// only): the day's goal spread evenly over a window (9:00–20:00), and a reminder once what you
/// should have had by then is at least one glass more than what you logged. Nina plans them again
/// on every change – a glass logged on any device moves them on or takes them away – so they never
/// nag once you have caught up, and none come once the goal is reached.
public enum WaterReminders {
    /// The window on the clock: no reminder before 9:00 or after 20:00.
    public static let windowStart = 9 * 60
    public static let windowEnd = 20 * 60
    /// At least this long between two reminders.
    public static let step = 120
    /// Today's first reminder comes at least this long from now (planning again while you use
    /// Nina doesn't ring at once).
    public static let lead = 30
    /// At most this many reminders a day.
    public static let limit = 3
    /// Times are rounded up to this grid, so planning again a minute later asks for the same ones.
    public static let grid = 15
    /// A reminder within this long after a meal's usual time may ring; others arrive quietly.
    public static let afterMeal = 60

    /// The times (minutes after midnight of the day, on the clock) of the day's reminders, earliest
    /// first, at most `limit`. `now`: minutes after the day's midnight (nil for a day still ahead:
    /// nothing logged yet, from the window's start). `logged`, `goal` and `glass` in ml. None
    /// without a goal or a glass, or once the goal is reached.
    public static func plan(now: Int?, logged: Double, goal: Double, glass: Double,
                            windowStart: Int = WaterReminders.windowStart, windowEnd: Int = WaterReminders.windowEnd,
                            step: Int = WaterReminders.step, lead: Int = WaterReminders.lead,
                            limit: Int = WaterReminders.limit) -> [Int] {
        guard goal > 0, glass > 0, logged + 1e-9 < goal, windowEnd > windowStart, limit > 0 else { return [] }
        let span = Double(windowEnd - windowStart)
        // Behind by a glass from here on: what you should have had reaches logged + glass.
        let needed = min(logged + glass, goal)
        let behindFrom = Double(windowStart) + span * needed / goal
        var first = Int(behindFrom.rounded(.up))
        if let now { first = max(first, now + lead) }
        first = max(first, windowStart)
        first = roundedUp(first, to: grid)
        var times: [Int] = []
        var time = first
        while time <= windowEnd, times.count < limit {
            times.append(time)
            time += max(step, grid)
        }
        return times
    }

    /// `minutes` rounded up to the next multiple of `grid`.
    static func roundedUp(_ minutes: Int, to grid: Int) -> Int {
        guard grid > 1 else { return minutes }
        let remainder = ((minutes % grid) + grid) % grid
        return remainder == 0 ? minutes : minutes + grid - remainder
    }

    /// A reminder at `minutes` comes within the hour after a meal's usual time (`mealMinutes`):
    /// it may ring. Others arrive quietly (no sound, the screen stays dark).
    public static func isAfterMeal(_ minutes: Int, mealMinutes: [Int]) -> Bool {
        mealMinutes.contains { meal in minutes >= meal && minutes - meal <= afterMeal }
    }

    /// The banner: "💧 Time for a glass".
    public static let title = "\u{1F4A7} Time for a glass"

    /// "1.0 of 2.4 l so far" (litres with one decimal; `liters` writes them).
    public static func body(logged: Double, goal: Double, liters: (Double) -> String = WaterReminders.liters) -> String {
        "\(liters(logged)) of \(liters(goal)) l so far"
    }

    /// 1000 → "1.0", 2400 → "2.4" (one decimal, `DisplayNumber`).
    public static func liters(_ milliliters: Double) -> String {
        DisplayNumber.fixed(max(0, milliliters) / 1000, decimals: 1)
    }

    /// The bigger button: two glasses, at most the 5,000 ml one log may add.
    public static func bigAmount(glass: Double) -> Double {
        min(glass * 2, WaterAmount.range.upperBound)
    }
}
