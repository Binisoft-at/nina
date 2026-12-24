import SwiftUI
import BinisoftKit
import NinaCore

/// Nina's quick logs in a meal card (round 9, `QuickLog`), after the meal's entries:
/// - working: "Nina is logging “…”…", the names as they stream in, "Still working…" after 12 s, Stop;
/// - done: the report – the short headline with the total ("Nina added 3 foods to Breakfast ·
///   777 kcal"; VoiceOver hears the one with every name), a row per thing logged with its tag
///   ("✦ New · Estimate", "Yours", "Built-in", "Saved meal"), Remove on a repeat ("Already at
///   Lunch – kept both"), Check › (the first new food), Open in Ask Nina, ×;
/// - failed: why, with Try Again, Settings → AI, Open in Ask Nina or Edit – the text is never lost;
/// - review (round 10, "Review before adding"): "Nina's suggestion for “…”", what it holds, Review
///   (`LogReviewSheet`) and Add (as it is now, with Undo); × cancels it (with Undo).
///
/// Each row sits on the card (`.ninaRowSurface()`); buttons are borderless, so a tap on one never
/// counts as a tap on the row. A finished report plays the success haptic; `QuickLog` announces
/// the report's headline or the failure to VoiceOver.
struct QuickLogRows: View {
    let day: DayKey
    let meal: String

    @Environment(AppModel.self) private var app

    init(day: DayKey, meal: String) {
        self.day = day
        self.meal = meal
    }

    var body: some View {
        let quickLog = QuickLog.current(app)
        // The row's identity is its scroll target (the `quicklog` screenshots scroll to the
        // report): the Mac's list finds a row it hasn't drawn yet only by its ForEach id.
        ForEach(quickLog.jobs(day: day, meal: meal), id: \.scrollID) { job in
            QuickLogRow(job: job, quickLog: quickLog)
                .selectionDisabled()
                .listRowSeparator(.hidden)
                .ninaRowSurface()
        }
    }

    /// A job's row as a scroll target in Today's list.
    static func rowID(_ id: UUID) -> String {
        "quicklog-" + id.uuidString
    }
}

extension QuickLogJob {
    /// The job's row in Today's list, as a scroll target (`QuickLogRows.rowID`).
    var scrollID: String { QuickLogRows.rowID(id) }
}

/// One quick log in the meal card.
private struct QuickLogRow: View {
    let job: QuickLogJob
    let quickLog: QuickLog

    @Environment(AppModel.self) private var app
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    /// The smallest tap target (28 on the Mac).
    private static var hit: CGFloat {
        #if os(macOS)
        return 28
        #else
        return NinaSpace.hitTarget
        #endif
    }

    var body: some View {
        content
            .padding(.vertical, NinaSpace.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ninaAnimation(NinaMotion.snappy, value: job.state)
            .sensoryFeedback(NinaHaptic.success, trigger: job.report != nil) { old, new in !old && new }
    }

    @ViewBuilder
    private var content: some View {
        switch job.state {
        case .waiting:
            pending(names: [], slow: false, waiting: true)
        case .working(let names, let slow):
            pending(names: names, slow: slow, waiting: false)
        case .done(let report):
            done(report)
        case .failed(let problem):
            failed(problem)
        case .undone:
            EmptyView()
        case .review:
            review
        }
    }

    // MARK: Review (round 10)

    /// "Nina's suggestion for “2 Semmeln …”" · "3 foods · 412 kcal · not added yet" · Review, Add.
    private var review: some View {
        let waiting = quickLog.review(for: job.id)
        return VStack(alignment: .leading, spacing: NinaSpace.s) {
            HStack(alignment: .top, spacing: NinaSpace.s) {
                Image(systemName: "sparkles")
                    .foregroundStyle(NinaColor.accentInk)
                    .frame(width: NinaSpace.xxl)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(reviewHeadline(waiting))
                        .font(NinaFont.rowDetail.weight(.semibold))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if let waiting {
                        Text("\(waiting.countText) \u{00B7} \(Fmt.energy(waiting.totals.energy)) \u{00B7} not added yet")
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                Button {
                    quickLog.discard(job.id, app: app)
                } label: {
                    Image(systemName: "xmark")
                        .font(NinaFont.label)
                        .foregroundStyle(Color.secondary)
                        .frame(minWidth: Self.hit, minHeight: Self.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Cancel Nina's suggestion")
                .accessibilityHint("Nothing is added, with Undo")
            }
            actions {
                action("Review", hint: "Shows Nina's suggestion to check and change before adding") {
                    app.openLogReview(job.id)
                }
                action("Add", hint: "Adds the suggestion as it is now – with your changes, if you made any. Undo takes it back") {
                    quickLog.add(job.id, app: app)
                }
            }
        }
    }

    private func reviewHeadline(_ review: LogReview?) -> String {
        switch review?.origin ?? .typed {
        case .photo: return "Nina's suggestion from your photo"
        case .call: return "Nina's suggestion from your check-in"
        case .typed: return "Nina's suggestion for \u{201C}\(job.request.text)\u{201D}"
        }
    }

    // MARK: Working

    /// Every row's text starts at the same place: a leading icon `NinaSpace.xxl` wide, then
    /// `NinaSpace.s` (the report's rows and the buttons are indented by as much).
    private func pending(names: [String], slow: Bool, waiting: Bool) -> some View {
        HStack(alignment: .top, spacing: NinaSpace.s) {
            if waiting {
                Image(systemName: "hourglass")
                    .foregroundStyle(NinaColor.accentInk)
                    .frame(width: NinaSpace.xxl)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: NinaSpace.xxl)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text("Nina is logging \u{201C}\(job.request.text)\u{201D}\u{2026}")
                    .font(NinaFont.rowDetail.weight(.semibold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !names.isEmpty {
                    // The ✦ sits inline, so the names start at the headline's edge and wrap back
                    // to it; the dot stays with the name before it (a no-break space).
                    Text("\(Image(systemName: "sparkles")) \(names.joined(separator: "\u{00A0}· "))")
                        .font(NinaFont.note)
                        .foregroundStyle(NinaColor.accentInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        // VoiceOver hears the names, not "Sparkles".
                        .accessibilityLabel(names.joined(separator: ", "))
                        .transition(.opacity)
                }
                if waiting {
                    Text("Waits for the one before")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                } else if slow {
                    Text("Still working\u{2026}")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                }
            }
            // The text takes all the room up to Stop (a Spacer would share it and wrap early).
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Stop") { quickLog.stop(job.id) }
                .font(NinaFont.label)
                .foregroundStyle(NinaColor.accentInk)
                .frame(minWidth: Self.hit, minHeight: Self.hit)
                .contentShape(Rectangle())
                .buttonStyle(.borderless)
                .accessibilityHint("Nothing is added. Your text stays here.")
        }
    }

    // MARK: Done

    private func done(_ report: AIQuickLog.Report) -> some View {
        let rows = report.rows.filter { !quickLog.isRemoved($0, of: job.id) }
        let newFood = quickLog.firstNewFood(of: job.id, app: app)
        return VStack(alignment: .leading, spacing: NinaSpace.s) {
            HStack(alignment: .top, spacing: NinaSpace.s) {
                Image(systemName: "sparkles")
                    .foregroundStyle(NinaColor.accentInk)
                    .frame(width: NinaSpace.xxl)
                    .accessibilityHidden(true)
                Text(Self.shownHeadline(report))
                    .font(NinaFont.rowDetail.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    // VoiceOver hears every name (the toast and the announcement say the same).
                    .accessibilityLabel(report.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                dismissButton
            }
            // Everything under the headline starts where its text does, in one column.
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                ForEach(rows) { row in
                    reportRow(row)
                }
                ForEach(Array(report.leftOut.enumerated()), id: \.offset) { _, line in
                    Label {
                        Text(line)
                    } icon: {
                        Image(systemName: "minus.circle")
                    }
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                if !report.note.isEmpty {
                    Text(report.note)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                actions(indented: false) {
                    if let newFood {
                        action("Check \u{203A}", hint: "Opens \(newFood.displayName(app.settings.language)) to check its values") {
                            app.present(.food(newFood))
                        }
                    }
                    action("Open in Ask Nina", hint: "Asks Nina about it in the chat") {
                        app.askNina(job.request.text, newChat: true, note: report.chatNote.isEmpty ? nil : report.chatNote)
                    }
                }
            }
            .padding(.leading, Self.indent)
        }
    }

    /// The done row's headline: the short one – the rows under it name the foods – with the total,
    /// "Nina added 3 foods to Breakfast · 777 kcal". No-break spaces keep "· 777 kcal" together
    /// with the line before it and "kcal" with its number.
    private static func shownHeadline(_ report: AIQuickLog.Report) -> String {
        guard !report.rows.isEmpty else { return report.short }
        return report.short + "\u{00A0}· " + Fmt.energy(report.energy, showUnit: false) + "\u{00A0}kcal"
    }

    private func reportRow(_ row: AIQuickLog.Report.Row) -> some View {
        let isNew = quickLog.isNewFood(row, of: job.id)
        return HStack(alignment: .center, spacing: NinaSpace.s) {
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                        tag(row.tag, isNew: isNew)
                        title(row.title)
                    }
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        tag(row.tag, isNew: isNew)
                        title(row.title)
                    }
                }
                if !row.detail.isEmpty {
                    Text(row.detail)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: NinaSpace.s)
            if row.isRepeat, !(row.entryID ?? "").isEmpty {
                Button("Remove") { quickLog.remove(row, of: job.id, app: app) }
                    .font(NinaFont.label)
                    .foregroundStyle(NinaColor.alertInk)
                    .frame(minWidth: Self.hit, minHeight: Self.hit)
                    .contentShape(Rectangle())
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(row.title)")
                    .accessibilityHint("Takes this second one out again, with Undo")
            }
        }
    }

    private func tag(_ text: String, isNew: Bool) -> some View {
        Text(text)
            .font(NinaFont.micro)
            .foregroundStyle(isNew ? NinaColor.accentInk : NinaColor.neutralInk)
            .padding(.horizontal, NinaSpace.s)
            .padding(.vertical, NinaSpace.xxs)
            .ninaTinted(isNew ? NinaColor.accent : NinaColor.neutral, in: Capsule())
            .fixedSize()
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(NinaFont.row)
            .lineLimit(2)
    }

    // MARK: Failed

    private func failed(_ problem: QuickLogProblem) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            HStack(alignment: .top, spacing: NinaSpace.s) {
                Image(systemName: problem == .interrupted ? "pause.circle" : "exclamationmark.circle")
                    .foregroundStyle(NinaColor.outsideInk)
                    .frame(width: NinaSpace.xxl)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(problem.text)
                        .font(NinaFont.rowDetail.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\u{201C}\(job.request.text)\u{201D}")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                dismissButton
            }
            actions {
                if problem.canTryAgain {
                    action("Try Again", hint: "Sends it to Nina once more") { quickLog.retry(job.id, app: app) }
                }
                if problem.opensSettings {
                    action("Settings \u{2192} AI", hint: "Check the key and the credit") { openAISettings() }
                }
                if problem.opensChat {
                    action("Open in Ask Nina", hint: "Asks Nina about it in the chat") {
                        app.askNina(job.request.text, newChat: true)
                    }
                }
                if problem.canEdit {
                    action("Edit", hint: "Puts the text back into Log Food") { edit() }
                }
            }
        }
    }

    // MARK: Parts

    private var dismissButton: some View {
        Button {
            quickLog.dismiss(job.id)
        } label: {
            Image(systemName: "xmark")
                .font(NinaFont.label)
                // A plain grey: the hierarchical `.secondary` took the borderless button's tint
                // (a pale mint, too faint for a control on the Mac).
                .foregroundStyle(Color.secondary)
                .frame(minWidth: Self.hit, minHeight: Self.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Dismiss")
    }

    /// Where the text after a row's leading icon starts: the icon's `NinaSpace.xxl`, then `NinaSpace.s`.
    private static let indent = NinaSpace.xxl + NinaSpace.s

    /// The buttons side by side, or one under the other when they don't fit; `indented`: they
    /// start at `indent` (false where their column already does).
    private func actions<Buttons: View>(indented: Bool = true, @ViewBuilder _ buttons: () -> Buttons) -> some View {
        let made = buttons()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.l) { made }
            VStack(alignment: .leading, spacing: 0) { made }
        }
        .padding(.leading, indented ? Self.indent : 0)
    }

    private func action(_ title: String, hint: String, _ perform: @escaping () -> Void) -> some View {
        Button(title, action: perform)
            .font(NinaFont.label)
            .foregroundStyle(NinaColor.accentInk)
            // 44 pt wide too ("Edit" alone is about 28), the word still where the rows' text starts.
            .frame(minWidth: Self.hit, minHeight: Self.hit, alignment: .leading)
            .contentShape(Rectangle())
            .buttonStyle(.borderless)
            .accessibilityHint(hint)
    }

    /// Edit: the text goes back into Log Food for this day and meal; the row goes.
    private func edit() {
        let request = job.request
        quickLog.dismiss(job.id)
        app.openComposer(.meal(day: request.target.day, meal: request.target.meal), text: request.text)
    }

    /// Settings → AI: on iPhone and iPad its own sheet (as the chat's "Open Settings → AI"), on
    /// the Mac the Settings window on its AI tab.
    private func openAISettings() {
        #if os(macOS)
        MacSettingsTab.select(.ai)
        openSettings()
        #else
        app.present(.aiSettings)
        #endif
    }
}
