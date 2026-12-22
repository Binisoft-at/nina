import Foundation

/// The one symbol, label and tone of a pace state – the same on Today, the check-in, Body, the
/// watch and the widgets, so "Slower than planned" never shows ↗ in one place and ↘ in another.
///
/// Slower and faster than planned get the tortoise and the hare, not arrows: an arrow says where
/// the rate sits against the plan's corridor, and for a cut losing more slowly than planned that
/// is "up" – read as gaining. The animals say the state without colour and without a direction.
/// Arrows stay for a plain trend without a plan: gaining ↗, losing ↘, holding →.
public struct PaceSymbol: Equatable, Hashable, Sendable {
    /// What the pace says.
    public enum State: String, CaseIterable, Sendable {
        /// In the plan's range.
        case onTrack
        /// Behind the plan (gaining or losing too slowly).
        case slower
        /// Ahead of the plan (gaining or losing too fast; while maintaining, moving either way).
        case faster
        /// Outside on the same side at enough check-ins in a row.
        case offTrack
        /// Not enough weigh-ins yet.
        case gathering
        /// The rate starts again after a calorie change.
        case newTargets
        /// The review weight is reached: the phase review decides.
        case review
        /// Coaching is paused.
        case paused
        /// A plain trend without a plan's range.
        case gaining, losing, holding
    }

    /// How it reads in the app's colours (`NinaTone` in the app: the same names).
    public enum Tone: String, CaseIterable, Sendable {
        case onTrack, outside, alert, neutral, body
    }

    public let state: State

    public init(_ state: State) {
        self.state = state
    }

    /// The SF Symbol (exists on iOS, macOS and watchOS).
    public var symbol: String {
        switch state {
        case .onTrack: "checkmark.circle.fill"
        case .slower: "tortoise.fill"
        case .faster: "hare.fill"
        case .offTrack: "exclamationmark.triangle.fill"
        case .gathering: "hourglass"
        case .newTargets: "arrow.triangle.2.circlepath"
        case .review: "flag.pattern.checkered"
        case .paused: "pause.circle.fill"
        case .gaining: "arrow.up.right"
        case .losing: "arrow.down.right"
        case .holding: "arrow.right"
        }
    }

    /// The words, the same as the weight status and the check-in's verdict ("Slower than planned").
    public var label: String {
        switch state {
        case .onTrack: WeightSignal.Status.inRange.title
        case .slower: WeightSignal.Status.slower.title
        case .faster: WeightSignal.Status.faster.title
        case .offTrack: CheckInVerdict.offTarget.title
        case .gathering: WeightSignal.Status.gathering.title
        case .newTargets: "New targets"
        case .review: CheckInVerdict.checkpoint.title
        case .paused: "Paused"
        case .gaining: "Gaining"
        case .losing: "Losing"
        case .holding: "Holding"
        }
    }

    /// The words for a narrow face (Lock Screen and watch, rectangular and inline), where "Slower
    /// than planned" would be cut: "Slower", "Faster", "In range", "Off track" …
    public var shortLabel: String {
        switch state {
        case .onTrack: "In range"
        case .slower: "Slower"
        case .faster: "Faster"
        case .offTrack: "Off track"
        case .gathering: "Gathering"
        case .newTargets: "New targets"
        case .review: "Review"
        case .paused: "Paused"
        case .gaining: "Gaining"
        case .losing: "Losing"
        case .holding: "Holding"
        }
    }

    /// A snapshot's status word (`CoachSnapshot.Weight.word`) as its `shortLabel`; a word this
    /// build doesn't know stays as it is; nil for none.
    public static func shortWord(_ word: String?) -> String? {
        guard let word, !word.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return PaceSymbol(word: word)?.shortLabel ?? word
    }

    public var tone: Tone {
        switch state {
        case .onTrack: .onTrack
        case .slower, .faster: .outside
        case .offTrack: .alert
        case .review: .body
        case .gathering, .newTargets, .paused, .gaining, .losing, .holding: .neutral
        }
    }

    /// Outside the plan's range (slower, faster or off track).
    public var isOutside: Bool {
        state == .slower || state == .faster || state == .offTrack
    }

    // MARK: From the coach's states

    /// A weight status; `offTrack`: the check-ins agree it has been outside on that side long
    /// enough (`WeightSignal.Status.isOffTrack`).
    public init(_ status: WeightSignal.Status, offTrack: Bool = false) {
        switch status {
        case .inRange: state = .onTrack
        case .slower: state = offTrack ? .offTrack : .slower
        case .faster: state = offTrack ? .offTrack : .faster
        case .gathering: state = .gathering
        }
    }

    /// A check-in's verdict.
    public init(_ verdict: CheckInVerdict) {
        switch verdict {
        case .inRange: state = .onTrack
        case .slower: state = .slower
        case .faster: state = .faster
        case .offTarget: state = .offTrack
        case .gathering: state = .gathering
        case .checkpoint: state = .review
        }
    }

    /// The status line of Today, Body and the widgets (`WeightSignal.StatusLine`).
    public init(_ line: WeightSignal.StatusLine) {
        switch line.state {
        case .status(let status): self.init(status)
        case .offTrack: self.init(State.offTrack)
        case .newTargets: self.init(State.newTargets)
        case .paused: self.init(State.paused)
        }
    }

    /// The status word a snapshot carries (`CoachSnapshot.Weight.word`, `WatchCoach.Status.word`):
    /// "In range", "Slower than planned", "Off track", "New targets", "Paused" …; nil for none
    /// or a word a newer build adds.
    public init?(word: String?) {
        guard let word = word?.trimmingCharacters(in: .whitespaces), !word.isEmpty else { return nil }
        guard let state = State.allCases.first(where: { PaceSymbol($0).label.caseInsensitiveCompare(word) == .orderedSame })
            ?? PaceSymbol.prefixed(word) else { return nil }
        self.state = state
    }

    /// "New targets since Tue · …", "Paused · until 12 Feb": a whole status line's start.
    private static func prefixed(_ line: String) -> State? {
        let lower = line.lowercased()
        if lower.hasPrefix("new targets") { return .newTargets }
        if lower.hasPrefix("paused") { return .paused }
        return nil
    }

    // MARK: A plain trend

    /// A change in kg (a week's rate, or between two weigh-ins) as a trend: within ±`deadband`
    /// it holds.
    public static func trend(kilograms change: Double, deadband: Double = 0.005) -> PaceSymbol {
        guard change.isFinite else { return PaceSymbol(.holding) }
        if change > abs(deadband) { return PaceSymbol(.gaining) }
        if change < -abs(deadband) { return PaceSymbol(.losing) }
        return PaceSymbol(.holding)
    }
}
