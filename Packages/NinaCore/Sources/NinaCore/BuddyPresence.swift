import Foundation

// How much of Nina, the buddy, shows on screen (Unison Buddy Design System v1.0, "Buddy presence"):
// full, compact (the default) or quiet. One setting for all devices, kept in the synced settings
// (`SyncedSettings.buddyPresence`, JSON in `NinaProfile.syncedSettings` – no CloudKit schema
// change). Quiet takes away the decorative figures and the hints nobody asked for; Ask Nina and
// every normal feature stay where they are. The watch and the widgets never show the figure.

/// How present Nina, the buddy, is on screen: Settings → Nina on screen.
public enum BuddyPresence: String, Codable, Sendable, CaseIterable {
    /// The figure at the places made for it (larger in cards), and short hints.
    case full
    /// A small figure and short hints – the default.
    case compact
    /// No decorative figure and no hints nobody asked for; Ask Nina (with AI on) and everything
    /// else stay where they are.
    case quiet

    /// What a device without the setting uses.
    public static let standard: BuddyPresence = .compact

    /// The picker's name.
    public var title: String {
        switch self {
        case .full: "Full"
        case .compact: "Compact"
        case .quiet: "Quiet"
        }
    }

    /// One sentence for the footer under the picker.
    public var detail: String {
        switch self {
        case .full: "Nina appears larger in cards and explanations, with short hints when something is worth a look."
        case .compact: "A small Nina beside short hints, so your numbers keep the room."
        case .quiet: "No figure and no hints you didn't ask for – Ask Nina and everything else stay where they are."
        }
    }

    /// The decorative figure shows (in cards, headers, empty states).
    public var showsFigure: Bool {
        self != .quiet
    }

    /// Nina may offer something unasked (a hint, an observation, an invitation). Explicit Ask
    /// Nina, results of what the person asked for and needed notices don't count and always show.
    public var showsProactiveHints: Bool {
        self != .quiet
    }

    /// The figure's side in a buddy card, in points: 96 in full, 56 in compact (Unison: 80–120 and
    /// 48–64), none when quiet. At the accessibility text sizes the text needs the room: 48 in
    /// full (above the text), none in compact.
    public func cardFigure(largeText: Bool) -> Double? {
        switch self {
        case .full: return largeText ? 48 : 96
        case .compact: return largeText ? nil : 56
        case .quiet: return nil
        }
    }

    /// A stored text read leniently ("Quiet", " full "); nil for anything else, also for a value
    /// a newer Nina may write one day (the caller then uses `standard`).
    public init?(text: String?) {
        guard let text else { return nil }
        self.init(rawValue: text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}
