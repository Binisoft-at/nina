import Foundation

/// The − and + next to a number you can also type (Goals & Plan): from a typed value to the next
/// multiple of the step ("2,037" + 50 → 2,050, − 50 → 2,000), always within the range. An empty
/// field (a value that isn't set yet) starts at `start` – the target weight at today's weight,
/// not at 0.
public enum NumberStep {
    public static func step(_ value: Double?, up: Bool, by step: Double, in range: ClosedRange<Double>, start: Double) -> Double {
        guard let value, value.isFinite, step > 0 else { return clamped(start, to: range) }
        let scaled = value / step
        let tolerance = 1e-9
        let next = up ? (scaled + tolerance).rounded(.down) + 1 : (scaled - tolerance).rounded(.up) - 1
        // Rounded to the step's own precision, so 0.1 steps never show 1.3000000000000003.
        let result = (next * step * 1_000_000).rounded() / 1_000_000
        return clamped(result, to: range)
    }

    /// A typed value within the range (something that isn't a number becomes the lower bound).
    public static func clamped(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(range.upperBound, max(range.lowerBound, value))
    }
}
