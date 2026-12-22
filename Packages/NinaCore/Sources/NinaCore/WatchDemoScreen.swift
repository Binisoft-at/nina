import Foundation

/// The watch's demo screens for CI screenshots (round 7): `-Demo -DemoScreen <name>[:variant…]`,
/// e.g. `today`, `amount`, `quick`, `today:aod`, `log:ax`, `today:workout`. The screenshot script passes the
/// name as given and writes "today-aod.png" (':' becomes '-'). Names open a page and, for the inner
/// screens, push one; the variants dim the screen as with the wrist down (Always On), turn on a
/// large text size, or show a made-up workout suggestion. Only with the demo store.
public struct WatchDemoScreen: Equatable, Sendable {
    public enum Name: String, CaseIterable, Sendable {
        /// The three pages.
        case today, log, coach
        /// The Crown amount for a demo food, and what dictation understood ("2 eggs and a toast").
        case amount, confirm
        /// Quick Calories with the Digital Crown (round 7).
        case quick
        /// The weigh-in, the day types and the weekly tape.
        case weighin, daytype, measure
    }

    public var name: Name
    /// `:aod` – Always On, the wrist down.
    public var isDimmed: Bool
    /// `:ax` – an accessibility text size.
    public var largeText: Bool
    /// `:workout` – a made-up workout suggestion on Today.
    public var showsWorkout: Bool

    public init(name: Name, isDimmed: Bool = false, largeText: Bool = false, showsWorkout: Bool = false) {
        self.name = name
        self.isDimmed = isDimmed
        self.largeText = largeText
        self.showsWorkout = showsWorkout
    }

    /// "today", "today:aod", "log:ax", "today:aod:ax"; nil for nil, empty or an unknown name
    /// (unknown variants are ignored).
    public static func parse(_ text: String?) -> WatchDemoScreen? {
        guard let text else { return nil }
        let parts = text.lowercased().split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first, let name = Name(rawValue: first) else { return nil }
        let variants = Set(parts.dropFirst())
        return WatchDemoScreen(name: name, isDimmed: variants.contains("aod"), largeText: variants.contains("ax"),
                               showsWorkout: variants.contains("workout"))
    }

    /// The page it opens on ("today", "log", "coach" – `WatchPage`'s raw values).
    public var page: String {
        switch name {
        case .today, .daytype: "today"
        case .log, .amount, .confirm, .quick: "log"
        case .coach, .weighin, .measure: "coach"
        }
    }

    /// A screen pushed on top of the page.
    public var pushesScreen: Bool {
        switch name {
        case .today, .log, .coach: false
        case .amount, .confirm, .quick, .weighin, .daytype, .measure: true
        }
    }

    /// The clock time Today's "Up next" is worked out at, so the shot is the same whenever CI runs:
    /// 18:15, a quarter of an hour before the demo's planned dinner ("Eaten as planned?"); with the
    /// workout, 14:30 (nothing due, so the workout's question comes first).
    public var nextUpMinutes: Int {
        showsWorkout ? 14 * 60 + 30 : 18 * 60 + 15
    }

    /// What dictation "heard" for the `confirm` screen.
    public static let dictation = "2 eggs and a toast"
    /// The food the `amount` screen opens (else the first recent food).
    public static let amountFood = "Skyr"
}
