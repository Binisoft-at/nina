import Foundation

/// What one glass of water may be: from a sip to a big bottle, in milliliters. The water sheet,
/// a nina://water link, Siri's "Log Water" and the Apple Health sync all ask here, so a Shortcut
/// with "ml=-250", "nan" or "1e9" can't subtract water, fill the day with nonsense or hand
/// Health a number it can't store.
public enum WaterAmount {
    /// The amounts one log may have (ml).
    public static let range: ClosedRange<Double> = 1...5000

    /// A real amount of water for one log.
    public static func isValid(_ milliliters: Double) -> Bool {
        milliliters.isFinite && range.contains(milliliters)
    }

    /// The amount in a link or Shortcut ("250", "0,5 l" is not one – milliliters only); nil when
    /// the text isn't a valid amount.
    public static func parse(_ text: String) -> Double? {
        guard let value = NumberText.parse(text), isValid(value) else { return nil }
        return value
    }

    /// "1 to 5,000 ml" for a message.
    public static let rangeText = "1 to 5,000 ml"
}
