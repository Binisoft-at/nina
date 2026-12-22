import Foundation

/// When Nina shows a Siri tip next to something you just did by hand ("Add water faster: say
/// “Log water in Nina”"): after you did it a few times on this device, until you close the tip or
/// used Siri for it. The counts live on the device (UserDefaults), never in iCloud.
public enum SiriTipRule {
    /// The tips: one per thing Siri can do faster.
    public enum Kind: String, CaseIterable, Sendable {
        case water, food, weighIn, savedMeal
    }

    /// Times done by hand before the tip shows.
    public static let threshold = 3

    /// The UserDefaults key of a kind's count.
    public static func countKey(_ kind: Kind) -> String { "nina.siriTip.\(kind.rawValue).count" }

    /// The UserDefaults key set when the tip was closed (or Siri was used for it).
    public static func doneKey(_ kind: Kind) -> String { "nina.siriTip.\(kind.rawValue).done" }

    /// Whether the tip shows: done often enough by hand, and not closed.
    public static func shows(count: Int, done: Bool) -> Bool {
        !done && count >= threshold
    }

    /// The count after one more time by hand (it stops growing once the tip shows).
    public static func counted(_ count: Int) -> Int {
        min(max(count, 0) + 1, threshold)
    }
}
