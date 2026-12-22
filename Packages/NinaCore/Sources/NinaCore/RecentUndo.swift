import Foundation

/// The last change that offered Undo, kept reachable after its toast is gone: Today's ⋯ menu
/// starts with 'Undo "Deleted Banana"' for `lifetime` (2 minutes), and VoiceOver gets the same as
/// an action. The undo itself runs at most once, whichever way it is reached (`RunOnce`).
public struct RecentUndo: Equatable, Sendable, Identifiable {
    public var id: UUID
    /// The toast's message: "Deleted Banana", "Added 250 ml water".
    public var message: String
    public var symbol: String?
    public var createdAt: Date

    /// How long the menu keeps offering it.
    public static let lifetime: TimeInterval = 2 * 60
    /// Longer messages are shortened in the menu.
    public static let titleLimit = 36

    public init(id: UUID = UUID(), message: String, symbol: String? = nil, createdAt: Date) {
        self.id = id
        self.message = message
        self.symbol = symbol
        self.createdAt = createdAt
    }

    /// Still offered at `now` (a clock moved back counts as expired).
    public func isAvailable(now: Date) -> Bool {
        let age = now.timeIntervalSince(createdAt)
        return age >= -1 && age < RecentUndo.lifetime
    }

    /// When the menu stops offering it.
    public var expiresAt: Date { createdAt.addingTimeInterval(RecentUndo.lifetime) }

    /// 'Undo "Deleted Banana"', shortened with "…" past `titleLimit` characters.
    public var menuTitle: String {
        "Undo “\(RecentUndo.shortened(message))”"
    }

    /// The VoiceOver action's name: "Undo Deleted Banana".
    public var accessibilityName: String {
        "Undo \(message)"
    }

    static func shortened(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > titleLimit else { return trimmed }
        let cut = trimmed.prefix(titleLimit - 1)
        // End at a word when one is close.
        if trimmed[cut.endIndex] == " " { return String(cut) + "…" }
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) >= titleLimit / 2 {
            return String(cut[..<space]).trimmingCharacters(in: .punctuationCharacters) + "…"
        }
        return String(cut) + "…"
    }
}

/// A closure that runs once, however often it is called: the toast's Undo button, the ⋯ menu and
/// VoiceOver's action all reach the same undo.
public final class RunOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (() -> Void)?

    public init(_ action: @escaping () -> Void) {
        self.action = action
    }

    /// Runs the closure the first time; true when it ran.
    @discardableResult
    public func run() -> Bool {
        lock.lock()
        let pending = action
        action = nil
        lock.unlock()
        guard let pending else { return false }
        pending()
        return true
    }

    public var hasRun: Bool {
        lock.lock()
        defer { lock.unlock() }
        return action == nil
    }
}
