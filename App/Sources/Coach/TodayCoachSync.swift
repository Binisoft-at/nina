import SwiftUI
import CoreData
import BinisoftKit
import NinaCore

// Today's "didn't stick" card. The plan is one synced text, so when two devices change it within
// the sync delay the later save wins: a check-in's applied +100 can vanish while the check-in still
// says Applied. When that is certain (`CheckInEngine.missingApplied`, through
// `NinaStore.missingCheckInChange`), Today shows a calm card: Apply Again adds the change from
// tomorrow the way the check-in does, with an Undo toast; Dismiss hides it on this device. Nothing
// changes the plan without a tap. Worked out with the rest of Today's coach parts
// (`TodayCoachState.missingChange`, once per data change or clock tick); the card sits under the
// coach card (DayView lists it).

/// What the card shows and whether it was dismissed on this device.
@MainActor
enum TodayCoachSync {
    /// The `MissingChange.id`s dismissed on this device, comma-separated, newest last
    /// (UserDefaults, never synced).
    nonisolated static let dismissedKey = "nina.coach.syncDismissed"
    /// Dismissals kept.
    nonisolated static let keptDismissals = 20

    /// The missing change to show today (`NinaStore.missingCheckInChange`). Only with iCloud on
    /// and once this launch has finished an import (`TodayCoachSyncImports`): a device still
    /// importing (a new one, or the Mac after a week asleep) may have the check-in but not yet the
    /// plan or its earlier versions. Never in the tour's practice diary or the demo (neither syncs).
    static func change(app: AppModel, today: DayKey, now: Date = Date()) -> CheckInEngine.MissingChange? {
        guard !app.isSandbox, app.mode.isSynced else { return nil }
        let imports = TodayCoachSyncImports.shared
        imports.start()
        guard imports.hasImported else { return nil }
        return app.store.missingCheckInChange(today: today, now: now)
    }

    nonisolated static func dismissals(_ stored: String) -> [String] {
        stored.split(separator: ",").map { String($0) }
    }

    nonisolated static func isDismissed(_ change: CheckInEngine.MissingChange, in stored: String) -> Bool {
        dismissals(stored).contains(change.id)
    }

    /// `stored` with `change` dismissed (the newest 20 kept).
    nonisolated static func dismissing(_ change: CheckInEngine.MissingChange, in stored: String) -> String {
        var ids: [String] = dismissals(stored).filter { $0 != change.id }
        ids.append(change.id)
        return ids.suffix(keptDismissals).joined(separator: ",")
    }

    // MARK: Text

    /// "Your +100 kcal didn't stick"
    nonisolated static func title(_ change: CheckInEngine.MissingChange) -> String {
        "Your \(CheckInSheetText.signedKcal(change.delta)) didn't stick"
    }

    /// One line on what happened.
    nonisolated static func message(_ change: CheckInEngine.MissingChange) -> String {
        "You applied it at your check-in on \(CheckInSheetText.day(change.checkIn.day)), but another device saved your "
            + "plan around the same time without it. Apply it again from tomorrow?"
    }

    nonisolated static let infoTitle = "Why this shows"

    nonisolated static var infoText: String {
        "Your plan is saved as one piece. When two devices change it within a few minutes (the Mac right after waking up, "
            + "say), the later save wins and the other change is lost. Nina shows this only when the change from your "
            + "latest check-in is surely missing. Apply Again adds it from tomorrow (Undo in the message takes it back); "
            + "Dismiss keeps your plan as it is."
    }
}

/// Whether this launch has finished an iCloud import (CloudKit mirroring events), for the card.
/// Listening starts with Today's first load, before the launch's first import has finished; if it
/// starts later, the card simply waits for the next import.
@MainActor
final class TodayCoachSyncImports {
    static let shared = TodayCoachSyncImports()

    private(set) var hasImported = false
    private var observer: NSObjectProtocol?

    /// Starts listening (once).
    func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification,
                                                          object: nil, queue: .main) { (note: Notification) in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                as? NSPersistentCloudKitContainer.Event,
                  event.type == .import, event.endDate != nil, event.succeeded else { return }
            MainActor.assumeIsolated {
                TodayCoachSyncImports.shared.hasImported = true
            }
        }
    }
}

/// The card's place in Today: a section of the list (one column) or the card itself (the day
/// column on a wide window) when there is something to show, else nothing.
struct TodayCoachSyncSection: View {
    /// Today's missing change (`TodayCoachState.missingChange`); nil shows nothing.
    let change: CheckInEngine.MissingChange?
    /// In Today's list (a section) or in the day column (just the card).
    let inList: Bool

    @AppStorage(TodayCoachSync.dismissedKey) private var dismissed = ""

    init(change: CheckInEngine.MissingChange?, inList: Bool = true) {
        self.change = change
        self.inList = inList
    }

    var body: some View {
        if let change, !TodayCoachSync.isDismissed(change, in: dismissed) {
            if inList {
                Section {
                    TodayCoachSyncCard(change: change, dismissed: $dismissed)
                        .ninaListCard()
                }
                .listSectionSeparator(.hidden)
            } else {
                TodayCoachSyncCard(change: change, dismissed: $dismissed)
            }
        }
    }
}

/// "Your +100 kcal didn't stick": Apply Again (with Undo) or Dismiss.
struct TodayCoachSyncCard: View {
    let change: CheckInEngine.MissingChange
    /// The dismissed changes (`TodayCoachSync.dismissedKey`), owned by the section.
    @Binding var dismissed: String

    @Environment(AppModel.self) private var app

    init(change: CheckInEngine.MissingChange, dismissed: Binding<String>) {
        self.change = change
        _dismissed = dismissed
    }

    var body: some View {
        NinaCard(TodayCoachSync.title(change), symbol: "arrow.triangle.2.circlepath", tint: NinaColor.accent,
                 info: NinaInfo(TodayCoachSync.infoTitle, TodayCoachSync.infoText)) {
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                Text(TodayCoachSync.message(change))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                buttons
                    .padding(.top, NinaSpace.xxs)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// The buttons in one row, or stacked when they don't fit (large text, narrow windows).
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.s + 2) {
                applyButton
                Spacer(minLength: 0)
                dismissButton
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                applyButton
                dismissButton
            }
        }
    }

    /// Filled (content on a card, so not glass), white on the action fill.
    private var applyButton: some View {
        Button("Apply Again") {
            applyAgain()
        }
        .buttonStyle(.borderedProminent)
        .tint(NinaColor.actionFill)
        .lineLimit(1)
        .accessibilityHint("Adds the change to your plan from tomorrow")
    }

    private var dismissButton: some View {
        Button("Dismiss") {
            dismiss()
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .accessibilityHint("Keeps your plan as it is and hides this card on this device")
    }

    /// The check-in's change from tomorrow on the plan as stored now; the toast's Undo puts the
    /// plan back. Asked again first: a second tap before Today has refreshed, or the plan with
    /// the change arriving in the meantime, adds nothing.
    private func applyAgain() {
        let store = app.store
        let today: DayKey = app.today
        guard store.missingCheckInChange(today: today)?.id == change.id else { return }
        let tomorrow: DayKey = today.adding(days: 1, calendar: store.calendar)
        let weightKg: Double = app.settings.bodyWeightKg ?? 0
        let undo: CoachUndo = store.reapplyCheckInChange(change, from: tomorrow, weightKg: weightKg)
        app.showUndo(undo, "\(CheckInSheetText.signedKcal(change.delta)) a day from tomorrow", symbol: "checkmark.circle.fill")
    }

    /// Hides the card on this device; the toast's Undo shows it again.
    private func dismiss() {
        let previous: String = dismissed
        let stored: Binding<String> = $dismissed
        withAnimation(.snappy) {
            dismissed = TodayCoachSync.dismissing(change, in: previous)
        }
        app.toasts.show("Plan kept as it is", symbol: "eye.slash") {
            withAnimation(.snappy) {
                stored.wrappedValue = previous
            }
        }
    }
}
