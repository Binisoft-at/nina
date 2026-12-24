import Foundation

// Round 10: Settings → "Start with the log field" (this device, off by default). With it on, Today's
// log field is ready to type – keyboard up – whenever Nina comes to the front on Today: a fresh
// start, back after `ReturnDay.resetAfter` (10 minutes) away, or on a new diary day. A quick look
// back in between, a link or reminder that picked something, a sheet or the tour leave it alone.

/// When Today's log field takes the focus by itself.
public enum LogFieldStart {
    /// Device-only UserDefaults key (Bool, default false).
    public static let storageKey = "nina.log.startInField"

    /// How Nina came to the front.
    public enum Moment: Equatable, Sendable {
        /// A fresh start of the app.
        case launch
        /// Back from the background. `backgroundedAt` nil: it never left (Control Center, a banner
        /// pulled down). `chosenAt`: a link or reminder picked a day after it left. `newDay`: the
        /// diary day changed meanwhile.
        case returned(backgroundedAt: Date?, chosenAt: Date?, newDay: Bool)
    }

    /// The field takes the focus: the setting is on, Today is the screen in front (no sheet, no
    /// tour, not the tour's practice page), and it is a fresh start or a return after a while.
    public static func focuses(isOn: Bool, moment: Moment, onToday: Bool, isCovered: Bool, now: Date,
                               resetAfter: TimeInterval = ReturnDay.resetAfter) -> Bool {
        guard isOn, onToday, !isCovered else { return false }
        switch moment {
        case .launch:
            return true
        case .returned(let backgroundedAt, let chosenAt, let newDay):
            guard let backgroundedAt else { return false }
            if let chosenAt, chosenAt > backgroundedAt { return false }
            return newDay || now.timeIntervalSince(backgroundedAt) >= resetAfter
        }
    }
}
