import SwiftUI
import BinisoftKit
import NinaCore

// Today's "didn't stick" card. The plan is one synced text, so when two devices change it within
// the sync delay the later save wins: a check-in's applied +100 can vanish while the check-in still
// says Applied. When that is certain (`CheckInEngine.missingApplied`, through
// `NinaStore.missingCheckInChange`), Today shows a calm card: Apply Again adds the change from
// tomorrow the way the check-in does, with an Undo toast; Dismiss hides it on this device. Nothing
// changes the plan without a tap. The card sits under the coach card (DayView lists it).

/// What the card shows and whether it was dismissed on this device.
@MainActor
enum TodayCoachSync {
    /// The `MissingChange.id`s dismissed on this device, comma-separated, newest last
    /// (UserDefaults, never synced).
    nonisolated static let dismissedKey = "nina.coach.syncDismissed"
    /// Dismissals kept.
    nonisolated static let keptDismissals = 20

    /// The last answer and the refresh key it belongs to (the card is worked out once per data
    /// change or clock tick of Today, not on every redraw).
    private static var memo: (key: String, change: CheckInEngine.MissingChange?)?

    /// The missing change to show on `day`: only on today, not in the tour's practice diary.
    static func change(app: AppModel, day: DayKey, refreshKey: String) -> CheckInEngine.MissingChange? {
        let today = app.today
        guard day == today, !app.isSandbox else { return nil }
        let key = "\(refreshKey)|\(today.rawValue)"
        if let memo, memo.key == key { return memo.change }
        let change: CheckInEngine.MissingChange? = app.store.missingCheckInChange(today: today)
        memo = (key: key, change: change)
        return change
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
            + "plan at the same time without it. Apply it again from tomorrow?"
    }

    nonisolated static let infoTitle = "Why this shows"

    nonisolated static var infoText: String {
        "Your plan is saved as one piece. When two devices change it within a few minutes (the Mac right after waking up, "
            + "say), the later save wins and the other change is lost. Nina shows this only when the change from your "
            + "latest check-in is surely missing. Apply Again adds it from tomorrow (Undo in the message takes it back); "
            + "Dismiss keeps your plan as it is."
    }
}

/// The card's place in Today's list: a section when there is something to show, else nothing.
struct TodayCoachSyncSection: View {
    let day: DayKey
    /// Today's coach refresh key (data version, day, clock tick): the card is worked out again
    /// when it changes.
    let refreshKey: String

    @Environment(AppModel.self) private var app
    @AppStorage(TodayCoachSync.dismissedKey) private var dismissed = ""

    init(day: DayKey, refreshKey: String) {
        self.day = day
        self.refreshKey = refreshKey
    }

    var body: some View {
        if let change = shownChange {
            Section {
                TodayCoachSyncCard(change: change, dismissed: $dismissed)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listSectionSeparator(.hidden)
        }
    }

    private var shownChange: CheckInEngine.MissingChange? {
        guard let change = TodayCoachSync.change(app: app, day: day, refreshKey: refreshKey) else { return nil }
        return TodayCoachSync.isDismissed(change, in: dismissed) ? nil : change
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
        VStack(alignment: .leading, spacing: 10) {
            titleRow
            Text(TodayCoachSync.message(change))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            buttons
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16, cornerRadius: 22)
        .accessibilityElement(children: .contain)
    }

    private var titleRow: some View {
        Label {
            Text(TodayCoachSync.title(change))
                .font(.headline)
        } icon: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .foregroundStyle(Brand.accent)
        }
        .info(TodayCoachSync.infoTitle, TodayCoachSync.infoText)
    }

    /// The buttons in one row, or stacked when they don't fit (large text, narrow windows).
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                applyButton
                Spacer(minLength: 0)
                dismissButton
            }
            VStack(alignment: .leading, spacing: 8) {
                applyButton
                dismissButton
            }
        }
    }

    private var applyButton: some View {
        Button("Apply Again") {
            applyAgain()
        }
        .primaryActionStyle()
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
    /// plan back.
    private func applyAgain() {
        let store = app.store
        let tomorrow: DayKey = app.today.adding(days: 1, calendar: store.calendar)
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
