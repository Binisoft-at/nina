import Foundation

// Round 10 ("Today: lean layout"): the coach in one compact card between the summary card and the
// meals. Collapsed it is one or two lines – the day type (and the running phase with its status),
// then the next coach thing: a card that waits ("Check-in due · Open"), the first open check, "All
// done today", or "On track". A chevron opens it in place with the details the big card used to
// show; check-ins, phases and the plan live on Progress → Body. Pure: the app hands in what
// `CoachBoard` and the body page's header say for the day.

/// What the compact coach card says for one day.
public struct CoachCardSummary: Equatable, Sendable {
    /// Today's running phase as the body page names it.
    public struct Phase: Equatable, Sendable {
        /// "Lean gain · week 3 of 16" (the name is the part before the first " · ").
        public var title: String
        /// "In range", "Slower", "Gathering data" …
        public var status: String
        /// The pace is where the plan wants it (in range, with a pace set, not paused).
        public var isOnTrack: Bool
        /// Coaching is paused.
        public var isPaused: Bool

        public init(title: String, status: String, isOnTrack: Bool, isPaused: Bool = false) {
            self.title = title
            self.status = status
            self.isOnTrack = isOnTrack
            self.isPaused = isPaused
        }

        /// "Lean gain".
        public var name: String {
            title.components(separatedBy: " · ").first?.trimmingCharacters(in: .whitespaces) ?? title
        }
    }

    public struct Input: Equatable, Sendable {
        /// The day type's title ("Gym day"); nil without day types.
        public var dayType: String?
        /// Today's running phase; nil on other days and without one.
        public var phase: Phase?
        /// The checks of the day (`CoachBoard.strip`).
        public var strip: [CoachBoard.StripItem]
        /// The coach card the board picked (`CoachBoard.card`).
        public var card: CoachBoard.Card?
        /// Today's checks are all ticked off.
        public var allChecksDone: Bool
        /// "Week avg 2,380 of 2,400" once two days of the week are logged.
        public var weekAverage: String?
        /// The day shown is today.
        public var isToday: Bool

        public init(dayType: String? = nil, phase: Phase? = nil, strip: [CoachBoard.StripItem] = [],
                    card: CoachBoard.Card? = nil, allChecksDone: Bool = false, weekAverage: String? = nil,
                    isToday: Bool = true) {
            self.dayType = dayType
            self.phase = phase
            self.strip = strip
            self.card = card
            self.allChecksDone = allChecksDone
            self.weekAverage = weekAverage
            self.isToday = isToday
        }
    }

    /// A coach card that waits, as one hint line: "Check-in due · Open".
    public struct Due: Equatable, Sendable {
        public var kind: CoachBoard.Card.Kind
        /// "Check-in due", "Phase review due", "Lean gain starts today".
        public var text: String
        /// "Open", "Measure", "Show".
        public var button: String
        /// What the button does: the card's own action when it only opens a sheet (the check-in,
        /// the review, the measurement); nil = the card opens in place (its buttons change the plan
        /// – Start, In a week, Got it – so they stay one more tap away, next to their details).
        public var action: CoachBoard.Action?

        public init(kind: CoachBoard.Card.Kind, text: String, button: String, action: CoachBoard.Action?) {
            self.kind = kind
            self.text = text
            self.button = button
            self.action = action
        }

        /// "Check-in due · Open".
        public var line: String { "\(text) \u{00B7} \(button)" }
    }

    /// The collapsed card's second line.
    public enum Next: Equatable, Sendable {
        /// A coach card waits.
        case due(Due)
        /// The first open check (tap it as on the strip) and how many more are open.
        case check(CoachBoard.StripItem, more: Int)
        /// Every check of today is ticked off.
        case allDone
        /// Nothing waits and the pace is fine (or there is no phase).
        case onTrack
        /// Nothing to add: the first line says it all (a phase that is off its pace, another day).
        case none

        /// "Check-in due · Open", "Creatine · +2 more", "All done today", "On track"; nil for `.none`.
        public var text: String? {
            switch self {
            case .due(let due): return due.line
            case .check(let item, let more): return more > 0 ? "\(item.title) \u{00B7} +\(more) more" : item.title
            case .allDone: return "All done today"
            case .onTrack: return "On track"
            case .none: return nil
            }
        }
    }

    public var input: Input
    /// The second line.
    public var next: Next
    /// The card shows at all: a day type, a phase, a check, a coach card or today's "all done".
    public var isShown: Bool
    /// The chevron: opening it shows more than the collapsed lines (every check, the phase and the
    /// week average, the waiting card's details, Ask Nina and the link to Progress → Body).
    public var hasDetails: Bool
    /// The first suggestion in Ask Nina, from what the coach shows ("Help me with this week's check-in").
    public var askPrompt: String
    /// VoiceOver: "Coach. Gym day. Lean gain, week 3 of 16, In range. Check-in due."
    public var spoken: String

    public init(_ input: Input) {
        self.input = input
        let due = input.card.map(CoachCardSummary.due(for:))
        let next = CoachCardSummary.next(input, due: due)
        self.next = next
        isShown = input.dayType != nil || input.phase != nil || !input.strip.isEmpty || input.card != nil
            || (input.isToday && input.allChecksDone)
        hasDetails = isShown && (input.isToday || input.card != nil || !input.strip.isEmpty || input.weekAverage != nil)
        askPrompt = CoachCardSummary.askPrompt(input)
        spoken = CoachCardSummary.spoken(input, next: next)
    }

    /// The first line's words after the day type: "Lean gain · week 3 of 16 · In range", "Paused",
    /// or nil without a phase.
    public var phaseLine: String? {
        guard let phase = input.phase else { return nil }
        if phase.isPaused { return "\(phase.name) \u{00B7} Paused" }
        return "\(phase.title) \u{00B7} \(phase.status)"
    }

    // MARK: Rules

    /// A waiting card as one line. The check-in, the review and the baseline open their sheet from
    /// the line; phase starts and ends, welcome back and the break question open the card in place.
    public static func due(for card: CoachBoard.Card) -> Due {
        switch card.kind {
        case .checkIn:
            return Due(kind: card.kind, text: "Check-in due", button: "Open", action: card.primary.action)
        case .review:
            return Due(kind: card.kind, text: "Phase review due", button: "Open", action: card.primary.action)
        case .baseline:
            return Due(kind: card.kind, text: "Baseline measurement due", button: card.primary.title, action: card.primary.action)
        case .phaseStart, .phaseEnd:
            return Due(kind: card.kind, text: card.title, button: "Show", action: nil)
        case .welcomeBack:
            return Due(kind: card.kind, text: "Welcome back", button: "Show", action: nil)
        case .pauseCheck:
            return Due(kind: card.kind, text: "Still on a break?", button: "Show", action: nil)
        }
    }

    /// A waiting card first, then the first open check, then "All done today", then "On track"
    /// (today, without a phase or with one on its pace).
    static func next(_ input: Input, due: Due?) -> Next {
        if let due { return .due(due) }
        let open = input.strip.filter { $0.state == .open }
        if let first = open.first { return .check(first, more: open.count - 1) }
        guard input.isToday else { return .none }
        if input.allChecksDone { return .allDone }
        if let phase = input.phase, !phase.isOnTrack || phase.isPaused { return .none }
        return .onTrack
    }

    /// Ask Nina's first suggestion: about the waiting card, else the phase, else the day type.
    static func askPrompt(_ input: Input) -> String {
        if let card = input.card {
            switch card.kind {
            case .checkIn: return "Help me with this week's check-in"
            case .review: return "Help me with my phase review"
            case .phaseStart: return "What changes when my next phase starts?"
            case .phaseEnd: return "What should come after this phase?"
            case .baseline: return "How do I take my baseline measurements?"
            case .welcomeBack, .pauseCheck: return "How do I get back into my plan?"
            }
        }
        if let phase = input.phase, !phase.isPaused { return "How is my \(phase.name) going?" }
        if let dayType = input.dayType, !dayType.isEmpty { return "What should I eat on a \(dayType)?" }
        return "How is my plan going?"
    }

    static func spoken(_ input: Input, next: Next) -> String {
        var parts = ["Coach"]
        if let dayType = input.dayType { parts.append(dayType) }
        if let phase = input.phase {
            let title = phase.title.replacingOccurrences(of: " \u{00B7} ", with: ", ")
            parts.append(phase.isPaused ? "\(phase.name), paused" : "\(title), \(phase.status)")
        }
        switch next {
        case .due(let due): parts.append(due.text)
        case .check(let item, let more): parts.append(more > 0 ? "Next: \(item.title), and \(more) more" : "Next: \(item.title)")
        case .allDone: parts.append("All done today")
        case .onTrack: parts.append("On track")
        case .none: break
        }
        return parts.joined(separator: ". ")
    }
}
