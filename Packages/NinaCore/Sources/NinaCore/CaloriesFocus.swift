import Foundation

/// What Nutrition's calories chart leads with (round 7): the period's average as a big number
/// and a line across the chart ("avg 2,357"), how it compares with the goal ("97 % of your goal"),
/// which day the chart points out before you touch it (the last logged one; its callout sits in a
/// row of its own above the chart, so it never covers a bar), and the room above the tallest bar
/// for the marks' labels.
public struct CaloriesFocus: Equatable, Sendable {
    /// The average against the goal: within ±10 % is on goal.
    public enum Lean: String, Equatable, Sendable {
        case onGoal, over, under
    }

    /// Below this many finished logged days the average is too thin for a line across the chart.
    public static let minimumDaysForLine = 3
    /// The goal band: ±10 %.
    public static let tolerance = 0.10
    /// Room above the tallest bar (or the band's top) for the labels on top of the bars (the
    /// Differentiate Without Colour glyphs) and the "avg" label.
    public static let headroom = 1.15
    /// Axis values closer to the goal than this share of the axis make way for its "goal" label.
    public static let goalLabelClearance = 0.08

    /// The average per finished logged day (nil without one).
    public let average: Double?
    /// The average as a share of the goal, rounded to whole percent: 97 (nil without a goal).
    public let goalPercent: Int?
    /// On goal, over or under (nil without a goal).
    public let lean: Lean?
    /// Draw the average as a line across the chart (3 or more finished logged days).
    public let showsLine: Bool

    /// - Parameters:
    ///   - average: the average kcal per finished logged day.
    ///   - target: the goal averaged over the same days (0 = none).
    ///   - loggedDays: finished logged days (today and "Log Is Incomplete" days don't count).
    public init(average: Double, target: Double, loggedDays: Int) {
        guard loggedDays > 0, average.isFinite, average >= 0 else {
            self.average = nil
            goalPercent = nil
            lean = nil
            showsLine = false
            return
        }
        self.average = average
        showsLine = loggedDays >= CaloriesFocus.minimumDaysForLine
        guard target > 0, target.isFinite else {
            goalPercent = nil
            lean = nil
            return
        }
        let share = average / target
        goalPercent = Int((share * 100).rounded())
        if share > 1 + CaloriesFocus.tolerance {
            lean = .over
        } else if share < 1 - CaloriesFocus.tolerance {
            lean = .under
        } else {
            lean = .onGoal
        }
    }

    /// The day the chart points out before you touch it: the last logged one (nil = none).
    /// - Parameter logged: per day of the period, oldest first, whether anything is logged.
    public static func defaultIndex(logged: [Bool]) -> Int? {
        logged.lastIndex(of: true)
    }

    /// The top of the chart's value axis: the tallest bar or the goal band's top, whichever is
    /// higher, with `headroom` for the labels on top (0 when there is nothing to draw).
    public static func axisTop(energies: [Double], targets: [Double]) -> Double {
        let bars = energies.filter(\.isFinite).max() ?? 0
        let band = (targets.filter(\.isFinite).max() ?? 0) * (1 + tolerance)
        let top = max(bars, band)
        guard top > 0 else { return 0 }
        return top * headroom
    }

    /// The value axis' numbers: about `count` round steps from 0 up to `top` (1, 2, 2.5 or 5 ×
    /// a power of ten), leaving out any closer to `goal` than `clearance` (a share of the axis),
    /// where the axis says "goal" instead.
    public static func axisTicks(top: Double, goal: Double?, count: Int = 4,
                                 clearance: Double = goalLabelClearance) -> [Double] {
        guard top > 0, top.isFinite, count > 0 else { return [] }
        let step = niceStep(top / Double(count))
        var ticks: [Double] = []
        var value = 0.0
        while value <= top + step * 0.001 {
            ticks.append(value)
            value += step
        }
        guard let goal, goal > 0 else { return ticks }
        let room = top * (clearance.isFinite ? max(clearance, 0) : goalLabelClearance)
        return ticks.filter { abs($0 - goal) >= room }
    }

    /// The share of the axis the "goal" label needs clear of other numbers: one label's height
    /// over the plot's, never less than `goalLabelClearance` and at most half the axis. At large
    /// text sizes the labels grow while the plot doesn't, so "2,000" next to a goal of 2,400 made
    /// way only at the default size.
    /// - Parameters:
    ///   - labelHeight: an axis label's height (pt): its font's point size, the glyphs' height.
    ///   - plotHeight: the plot's height (pt).
    public static func labelClearance(labelHeight: Double, plotHeight: Double) -> Double {
        guard labelHeight.isFinite, plotHeight.isFinite, labelHeight > 0, plotHeight > 0 else { return goalLabelClearance }
        return min(max(labelHeight / plotHeight, goalLabelClearance), 0.5)
    }

    /// The smallest of 1, 2, 2.5 or 5 × 10ⁿ at least `raw`.
    static func niceStep(_ raw: Double) -> Double {
        guard raw > 0, raw.isFinite else { return 1 }
        let magnitude = pow(10, floor(log10(raw)))
        for factor in [1.0, 2.0, 2.5, 5.0, 10.0] where factor * magnitude >= raw * 0.999 {
            return factor * magnitude
        }
        return 10 * magnitude
    }

    /// Where the "avg" label sits on its line: above it when the average is at or over the goal,
    /// under it below the goal – away from the goal band's middle either way.
    public static func averageLabelAbove(average: Double, goal: Double?) -> Bool {
        guard let goal, goal > 0 else { return true }
        return average >= goal
    }

    /// The period one step longer, to find logged days when this one has none (Week → Month →
    /// 3 Months → Year; nil for a year). Periods in days: 7, 30, 90, 365.
    public static func widerPeriod(than days: Int) -> Int? {
        [7, 30, 90, 365].first { $0 > days }
    }
}
