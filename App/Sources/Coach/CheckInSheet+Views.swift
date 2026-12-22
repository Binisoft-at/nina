import SwiftUI
import NinaCore

// Round 6 pieces of the weekly check-in, also used by the phase sheets: the verdict at the top of
// step 1 with the fast lane ("Skip to Next Week"), a stat row with a status pill under its value,
// the before → after table of every day type's calories, and the quiet celebration after saving.
// Plain values in, no store access.

// MARK: - Style

/// The check-in's states as tones (§4.4): in range = on track, slower / faster / off track =
/// outside the plan (warm, never red), gathering = neutral, the review weight = the body tint.
/// Every state also has its own symbol, so colour never stands alone.
enum CheckInSheetStyle {
    static func tone(_ verdict: CheckInVerdict) -> NinaTone {
        switch verdict {
        case .inRange: .onTrack
        case .slower, .faster, .offTarget: .outside
        case .gathering: .neutral
        case .checkpoint: .body
        }
    }

    /// The pill's symbol; nil = the tone's own.
    static func symbol(_ verdict: CheckInVerdict) -> String? {
        switch verdict {
        case .checkpoint: "flag.pattern.checkered"
        default: paceSymbol(verdict)
        }
    }

    // PaceSymbol: the pace against the plan as a speedometer (round 7) – the needle low for
    // slower, high for faster – not as arrows, which read as the weight going down or up (a slower
    // cut is weight going down, just less). Off target keeps the exclamation mark; in range has no
    // symbol of its own. Shared NinaCore `PaceSymbol` (another work package) is the same mapping;
    // switch to it once both are in.
    private static func paceSymbol(_ verdict: CheckInVerdict) -> String? {
        switch verdict {
        case .slower: "gauge.with.dots.needle.33percent"
        case .faster: "gauge.with.dots.needle.67percent"
        case .offTarget: "exclamationmark.circle"
        case .inRange, .gathering, .checkpoint: nil
        }
    }

    static func pill(_ verdict: CheckInVerdict) -> StatusPill {
        StatusPill(tone: tone(verdict), text: verdict.title, symbol: symbol(verdict))
    }

    /// The pill of a weight status (the words Progress and Today use); nil while it has none.
    static func pill(_ status: WeightSignal.Status?) -> StatusPill? {
        status.map { (status: WeightSignal.Status) -> StatusPill in pill(CheckInVerdict(status)) }
    }

    static func tone(_ status: CheckInStatus) -> NinaTone {
        switch status {
        case .onTrack: .onTrack
        case .watch, .offTrack: .outside
        }
    }

    static func tone(_ grade: AdherenceGrade) -> NinaTone {
        switch grade {
        case .good: .onTrack
        case .watch, .off: .outside
        }
    }

    static func pill(_ grade: AdherenceGrade) -> StatusPill {
        StatusPill(tone: tone(grade), text: grade.title, symbol: grade == .off ? "exclamationmark.circle" : nil)
    }
}

// MARK: - Verdict

/// The top of step 1 (§6 Weekly check-in): the verdict as a pill, one sentence – what Nina
/// suggests, or why nothing changes yet – and the fast lane to the decision.
struct CheckInVerdictHero: View {
    let pill: StatusPill
    let sentence: String
    /// "Skip to Next Week"; nil hides it.
    let onSkip: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            pill
            Text(sentence)
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
            if let onSkip {
                Button(action: onSkip) {
                    Label("Skip to Next Week", systemImage: "forward.end.fill")
                }
                .font(.subheadline.weight(.semibold))
                .ninaLink()
                .accessibilityHint("Goes straight to the decision. Every step stays one tap away with Back.")
            }
        }
        .padding(.vertical, NinaSpace.xxs)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Rows

/// A stat row whose status pill is given whole (its own symbol, e.g. "Slower than planned" with
/// an arrow pointing down): the label left, the number right and the pill under it; label over
/// value when it doesn't fit (as `ValueRow`).
struct CoachValueRow: View {
    let label: String
    let value: String
    let unit: String?
    let pill: StatusPill?

    init(label: String, value: String, unit: String? = nil, pill: StatusPill? = nil) {
        self.label = label
        self.value = value
        self.unit = unit
        self.pill = pill
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
                Text(label)
                    .font(NinaFont.row)
                Spacer(minLength: NinaSpace.m)
                valueColumn(.trailing)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(label)
                    .font(NinaFont.row)
                valueColumn(.leading)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func valueColumn(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: NinaSpace.xs) {
            MetricText(value: value, unit: unit, font: NinaFont.metricS)
                .lineLimit(1)
            if let pill {
                pill
            }
        }
    }
}

// MARK: - Before → after

/// One day type in `CoachChangeTable`.
struct CoachChangeRow: Identifiable, Equatable {
    /// The day type id ("" = every day).
    let id: String
    /// "🎾 Tennis"
    let title: String
    /// kcal now and after the change.
    let before: Double
    let after: Double
    /// "+25 g carbs" ("" without a macro change).
    let detail: String

    var changes: Bool { abs(after - before) >= 0.5 }

    init(id: String, title: String, before: Double, after: Double, detail: String) {
        self.id = id
        self.title = title
        self.before = before
        self.after = after
        self.detail = detail
    }
}

/// Every day type's calories before → after (§6: "🎾 Tennis 2,400 → 2,400", "🛋 Rest 2,150 →
/// 2,250"), the new number in the accent where it changes, the macro change under the name. At
/// the accessibility sizes each day type becomes a small stack.
struct CoachChangeTable: View {
    let rows: [CoachChangeRow]
    var beforeTitle: String = "Now"
    var afterTitle: String = "Tomorrow"

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            stacked
        } else {
            grid
        }
    }

    private var grid: some View {
        Grid(alignment: .leading, horizontalSpacing: NinaSpace.s, verticalSpacing: NinaSpace.s) {
            GridRow {
                Text("Day type")
                Text(beforeTitle)
                    .gridColumnAlignment(.trailing)
                Color.clear
                    .frame(width: 1, height: 1)
                Text(afterTitle)
                    .gridColumnAlignment(.trailing)
            }
            .font(NinaFont.label)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
            ForEach(rows) { (row: CoachChangeRow) in
                Divider()
                gridRow(row)
            }
        }
    }

    /// Modifiers on a `GridRow` apply to each of its cells, so VoiceOver reads the row from its
    /// first cell and the number cells stay quiet.
    private func gridRow(_ row: CoachChangeRow) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            names(row)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(row))
            Text(Fmt.energy(row.before, showUnit: false))
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Image(systemName: "arrow.right")
                .font(NinaFont.label)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            after(row)
                .accessibilityHidden(true)
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            ForEach(rows) { (row: CoachChangeRow) in
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    names(row)
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                        Text(Fmt.energy(row.before, showUnit: false))
                            .font(NinaFont.metricXS)
                            .foregroundStyle(.secondary)
                        Image(systemName: "arrow.right")
                            .font(NinaFont.label)
                            .foregroundStyle(.tertiary)
                        after(row)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(row))
            }
        }
    }

    private func names(_ row: CoachChangeRow) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(row.title)
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
            if !row.detail.isEmpty {
                Text(row.detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func after(_ row: CoachChangeRow) -> some View {
        MetricText(value: Fmt.energy(row.after, showUnit: false), unit: "kcal", font: NinaFont.metricS,
                   numericValue: row.after, tint: row.changes ? NinaColor.accentInk : nil)
            .lineLimit(1)
            .fixedSize()
    }

    private func spoken(_ row: CoachChangeRow) -> String {
        var text = "\(row.title): \(Fmt.energy(row.before)), \(afterTitle.lowercased()) \(Fmt.energy(row.after))"
        if !row.changes { text += ", unchanged" }
        if !row.detail.isEmpty { text += ", \(row.detail)" }
        return text
    }
}

extension CheckInSheetFacts {
    /// Every day type before → after a change of `delta` kcal a day from tomorrow (the proposal's
    /// table, and what the celebration says changes).
    func changeRows(_ delta: Double) -> [CoachChangeRow] {
        let plan = self.plan
        return evaluation.preview(delta).map { (change: CheckInEngine.TypeChange) -> CoachChangeRow in
            CoachChangeRow(id: change.typeID,
                           title: CheckInSheetText.dayType(change.typeID, plan: plan, empty: "Every day"),
                           before: change.before.energy, after: change.after.energy,
                           detail: CheckInSheetText.macroChange(protein: change.proteinChange, carbs: change.carbsChange,
                                                                fat: change.fatChange))
        }
    }

    /// After saving: "Week 4 done" (the phase's week of the check-in day) and what changes from
    /// tomorrow – the change a day and every day type's new calories – or that nothing does.
    func celebration(delta: Double) -> CheckInCelebration {
        let title = phase?.week(on: day).map { (week: Int) -> String in "Week \(week) done" } ?? "Check-in done"
        guard abs(delta) >= 0.5 else {
            return CheckInCelebration(title: title, detail: "Your targets stay as they are. See you next week.", rows: [])
        }
        return CheckInCelebration(title: title, detail: "\(CheckInSheetText.signedKcal(delta)) a day from tomorrow.",
                                  rows: changeRows(delta))
    }
}

// MARK: - Done

/// What the quiet celebration says after a check-in was saved (§5.11): "Week 4 done" and what
/// changes tomorrow.
struct CheckInCelebration: Equatable {
    let title: String
    let detail: String
    /// The day types' new targets ("What changes tomorrow"); empty when nothing changes.
    let rows: [CoachChangeRow]
}

/// The check-in after saving: the celebration card, what changes tomorrow, and Done. The save's
/// toast (with Undo) shows in the sheet meanwhile; Undo brings the decision back.
struct CheckInDoneView: View {
    let celebration: CheckInCelebration
    let onDone: () -> Void

    var body: some View {
        Form {
            Section {
                CelebrationCard(celebration.title, detail: celebration.detail)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if !celebration.rows.isEmpty {
                Section {
                    CoachChangeTable(rows: celebration.rows, beforeTitle: "Before", afterTitle: "Tomorrow")
                } header: {
                    Text("What changes tomorrow")
                }
            }
        }
        .formStyle(.grouped)
        .sheetActionBar(primary: SheetAction("Done", symbol: "checkmark", action: onDone))
    }
}
