import Foundation

/// The last change made outside the app's window – a widget button, a control, a notification
/// action – with what its Undo puts back. Out there no toast can show, so the app keeps this one
/// record (`<group>/Nina/last-action.json`): the widget offers Undo on a food log for two minutes
/// (`widgetWindow`), and the next time Nina comes to the front within ten minutes (`appWindow`)
/// Today shows the usual toast with Undo – "From the widget: Added Usual breakfast · 456 kcal".
/// Only the last one is kept; it is device-only (the App Group is never synced).
public struct LastExternalAction: Codable, Equatable, Sendable, Identifiable {
    /// The action's id (`WidgetAction.id`): the widget's Undo names it.
    public var id: UUID
    public var source: Source
    /// "Added Usual breakfast · 456 kcal", "+250 ml water", "Creatine done".
    public var text: String
    /// The toast's SF Symbol.
    public var symbol: String
    /// The diary day it changed (`DayKey` raw value).
    public var day: String
    /// When it was done.
    public var at: Date
    /// What it added to the day, so the widget can take it back at once on Undo.
    public var effect: Effect
    /// What Undo puts back.
    public var change: Change
    /// The app showed its toast for it already.
    public var isShownInApp: Bool
    /// It was undone (from the widget or the toast).
    public var isUndone: Bool

    /// Where it was done: the words in front of the toast.
    public enum Source: String, Codable, Sendable, CaseIterable {
        case widget, control, notification, shortcut

        /// "From the widget".
        public var phrase: String {
            switch self {
            case .widget: "From the widget"
            case .control: "From Control Center"
            case .notification: "From the notification"
            case .shortcut: "From Shortcuts"
            }
        }
    }

    /// What the action added to the day: kcal, ml of water and kcal moved from planned to eaten.
    public struct Effect: Codable, Equatable, Sendable {
        public var energy: Double
        public var water: Double
        public var planned: Double

        public init(energy: Double = 0, water: Double = 0, planned: Double = 0) {
            self.energy = energy.isFinite ? energy : 0
            self.water = water.isFinite ? water : 0
            self.planned = planned.isFinite ? planned : 0
        }

        public static let none = Effect()
    }

    /// An entry as it was before planned food was eaten (status, time, trash, change date).
    public struct EntryState: Codable, Equatable, Sendable {
        public var id: String
        public var status: String
        public var time: Date
        public var deletedAt: Date?
        public var modifiedAt: Date

        public init(id: String, status: String, time: Date, deletedAt: Date?, modifiedAt: Date) {
            self.id = id
            self.status = status
            self.time = time
            self.deletedAt = deletedAt
            self.modifiedAt = modifiedAt
        }
    }

    /// What Undo puts back (entry and water ids are uuid strings).
    public enum Change: Codable, Equatable, Sendable {
        /// Entries it added: Undo moves them to the trash (Recently Deleted, 30 days).
        case addedEntries([String])
        /// Planned entries it ate: Undo puts each back as it was.
        case ateEntries([EntryState])
        /// Water it added: Undo moves it to the trash.
        case addedWater([String])
        /// Water it moved to the trash: Undo brings it back.
        case removedWater([String])
        /// A daily check it set on `day`: Undo puts `previous` back ("done", "skipped", nil: open).
        case setCheck(id: String, previous: String?)
        /// Nothing to undo.
        case none

        public var isUndoable: Bool {
            switch self {
            case .addedEntries(let ids), .addedWater(let ids), .removedWater(let ids): !ids.isEmpty
            case .ateEntries(let states): !states.isEmpty
            case .setCheck: true
            case .none: false
            }
        }

        /// Food (entries added or eaten): the widget offers Undo for these; water and checks are
        /// taken back by tapping again.
        public var isFood: Bool {
            switch self {
            case .addedEntries, .ateEntries: true
            default: false
            }
        }
    }

    /// The widget's Undo shows this long after the action (seconds).
    public static let widgetWindow: TimeInterval = 120
    /// The app offers its toast this long after the action (seconds).
    public static let appWindow: TimeInterval = 600

    public init(id: UUID, source: Source = .widget, text: String, symbol: String = "checkmark.circle.fill", day: DayKey,
                at: Date, effect: Effect = .none, change: Change, isShownInApp: Bool = false, isUndone: Bool = false) {
        self.id = id
        self.source = source
        self.text = text
        self.symbol = symbol
        self.day = day.rawValue
        self.at = at
        self.effect = effect
        self.change = change
        self.isShownInApp = isShownInApp
        self.isUndone = isUndone
    }

    /// When the widget's Undo goes away.
    public var widgetUntil: Date { at.addingTimeInterval(LastExternalAction.widgetWindow) }

    /// The widget offers Undo at `date`: a food log, not undone, within `widgetWindow`.
    public func offersUndoInWidget(at date: Date) -> Bool {
        !isUndone && change.isFood && change.isUndoable && date >= at.addingTimeInterval(-60) && date < widgetUntil
    }

    /// The app shows its toast at `date`: not shown yet, not undone, within `appWindow` (a clock
    /// set back by more than a minute doesn't count).
    public func offersToastInApp(at date: Date) -> Bool {
        !isShownInApp && !isUndone && date >= at.addingTimeInterval(-60) && date.timeIntervalSince(at) < LastExternalAction.appWindow
    }

    /// "From the widget: Added Usual breakfast · 456 kcal".
    public var toastText: String { "\(source.phrase): \(text)" }

    /// A check state as the record keeps it ("done", "skipped"; nil: open).
    public static func stateText(_ state: CheckState?) -> String? {
        state?.rawValue
    }

    /// The check state back from the record (nil: open; unknown text: open).
    public static func state(_ text: String?) -> CheckState? {
        text.flatMap(CheckState.init(rawValue:))
    }
}
