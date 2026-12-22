import Foundation

/// Back to Today after a break (round 7): the watch app reopens on whatever page it was left on,
/// so an hour after logging it would still show Log instead of the glanceable Today page. Like
/// Apple's "Return to Clock", the watch goes back to Today when it was away longer than
/// `threshold` – never while a screen of its own is open (the weigh-in, the tape, the amount),
/// where the person was in the middle of something.
public enum WatchReturn {
    /// Away this long or longer: back to Today.
    public static let threshold: TimeInterval = 8 * 60

    /// Should the app show Today again? `inactiveSince`: when it last left the screen (nil:
    /// never, or it never left since launch); `screenIsOpen`: a pushed screen is on top of the
    /// pages.
    public static func resetsToToday(inactiveSince: Date?, now: Date, screenIsOpen: Bool = false) -> Bool {
        guard let inactiveSince, !screenIsOpen else { return false }
        let away = now.timeIntervalSince(inactiveSince)
        // A clock set back while away counts as no time.
        return away >= threshold
    }
}
