import Foundation

// The watch's Coach page and Today's "Up next" read the tiles the same way (round 7): what is
// still open, how many are handled, the open morning weigh-in as its own wide button on top.

extension WatchCoach {
    /// The tiles handled (done or "not today") and all of them: the Coach page's "2 of 4 done".
    public static func progress(_ tiles: [CoachBoard.StripItem]) -> (handled: Int, total: Int) {
        (tiles.filter { $0.state != .open }.count, tiles.count)
    }

    /// The first open tile, in the strip's order (weigh-in, tape, checks): what double tap
    /// does on the Coach page.
    public static func nextOpen(_ tiles: [CoachBoard.StripItem]) -> CoachBoard.StripItem? {
        tiles.first { $0.state == .open && act(for: $0) != nil }
    }

    /// The first open daily check: what "Up next" ticks when its next thing is the checks.
    public static func nextOpenCheck(_ tiles: [CoachBoard.StripItem]) -> CoachBoard.StripItem? {
        tiles.first { (item: CoachBoard.StripItem) -> Bool in
            guard item.state == .open, case .check? = act(for: item) else { return false }
            return true
        }
    }

    /// Daily checks still open (NextUp's `openChecks`).
    public static func openChecks(_ tiles: [CoachBoard.StripItem]) -> Int {
        tiles.filter { (item: CoachBoard.StripItem) -> Bool in
            guard item.state == .open, case .check? = act(for: item) else { return false }
            return true
        }.count
    }

    /// The morning weigh-in is open (NextUp's `weighInDue`; the Coach page puts it on top).
    public static func weighInOpen(_ tiles: [CoachBoard.StripItem]) -> Bool {
        tiles.contains { $0.state == .open && act(for: $0) == .weighIn }
    }

    /// The Coach page's grid: the tiles without the open weigh-in, which has its own wide button
    /// on top while it is open.
    public static func gridTiles(_ tiles: [CoachBoard.StripItem]) -> [CoachBoard.StripItem] {
        weighInOpen(tiles) ? tiles.filter { !($0.state == .open && act(for: $0) == .weighIn) } : tiles
    }

    /// "Today's checks, 2 of 4 done" for VoiceOver; "2 of 4 done" on screen (`spoken: false`).
    public static func progressText(_ tiles: [CoachBoard.StripItem], spoken: Bool = false) -> String {
        let counts = progress(tiles)
        let text = "\(counts.handled) of \(counts.total) done"
        return spoken ? "Today's checks, " + text : text
    }
}
