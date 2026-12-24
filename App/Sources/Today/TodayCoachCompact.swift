import SwiftUI
import NinaCore

// Round 10 ("Today: lean layout"): the coach in one compact card between the summary card and the
// meals (NinaCore `CoachCardSummary`). Collapsed: the day type and the running phase, then the next
// coach thing – a card that waits as one line ("Check-in due · Open"), the first open check, "All
// done today" or "On track". The chevron opens it in place (remembered on this device): every check,
// the week average, the waiting card's details and buttons, Ask Nina (the coach's question first in
// the chat) and Body progress. The tour's practice page always shows it open (its steps point at the
// checks).

/// The coach card's header row: the chevron lines up with the day type's pill, the first row when
/// the phase goes under it. Without a day type the header's centre, as any `.center` row.
private enum CoachHeaderFirstRow: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat {
        context[VerticalAlignment.center]
    }
}

private extension VerticalAlignment {
    static let coachHeaderFirstRow = VerticalAlignment(CoachHeaderFirstRow.self)
}

/// Today's compact coach card.
struct TodayCoachCompactCard: View {
    let day: DayKey
    let coach: TodayCoachState
    /// The day type (from the settings, so it is there on the first frame of a day).
    let chip: CoachBoard.Chip?

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Open or closed on this device.
    @AppStorage(TodayCoachCompactCard.storageKey) private var storedExpanded = false
    /// The demo's own open state (screenshots never write the device's choice).
    @State private var demoExpanded: Bool?

    /// Device-only UserDefaults: the card is open.
    static let storageKey = "nina.today.coachExpanded"

    /// The chevron's room in the header row (its tap area is larger).
    private static let chevronWidth: CGFloat = 24

    /// What the card says (`CoachCardSummary`), from the day's coach parts.
    static func summary(coach: TodayCoachState, chip: CoachBoard.Chip?, day: DayKey, today: DayKey) -> CoachCardSummary {
        let phase = coach.phaseLine.map { (line: TodayCoachPhaseLine) -> CoachCardSummary.Phase in
            CoachCardSummary.Phase(title: line.title, status: line.status, isOnTrack: line.ninaTone == .onTrack,
                                   isPaused: line.isPaused)
        }
        let strip = day >= today ? coach.board.strip : []
        return CoachCardSummary(CoachCardSummary.Input(dayType: chip?.title, phase: phase, strip: strip,
                                                       card: day == today ? coach.board.card : nil,
                                                       allChecksDone: coach.allChecksDone, weekAverage: coach.weekAverageText,
                                                       isToday: day == today))
    }

    private var summary: CoachCardSummary {
        TodayCoachCompactCard.summary(coach: coach, chip: chip, day: day, today: app.today)
    }

    private var isExpanded: Bool {
        if app.isSandbox { return true }
        if app.launch.isDemo { return demoExpanded ?? (app.launch.screen == "today-coach-open") }
        return storedExpanded
    }

    var body: some View {
        let summary = self.summary
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            header(summary)
            if isExpanded, summary.hasDetails {
                details(summary)
                    .transition(AnyTransition.opacity.combined(with: .move(edge: .top)))
            } else {
                nextLine(summary)
            }
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        #if os(macOS)
        // As the summary card: a hairline keeps its edge on the list's white.
        .overlay {
            RoundedRectangle(cornerRadius: NinaRadius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        }
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary.spoken)
        .sensoryFeedback(NinaHaptic.selection, trigger: isExpanded)
    }

    // MARK: Header

    /// The day type, the phase and the chevron; the phase goes under the chip when they don't fit.
    /// The chevron is centred on the first row of pills – the day type's (`coachHeaderFirstRow`), so
    /// it never floats between two stacked pills; on a lone pill the same air above and below it.
    private func header(_ summary: CoachCardSummary) -> some View {
        // The phase's status words: open, without a chip, or when no line under it speaks.
        let showsStatus = isExpanded || chip == nil || summary.next.text == nil
        return HStack(alignment: .coachHeaderFirstRow, spacing: NinaSpace.xs) {
            if typeSize.isAccessibilitySize {
                stackedLead(showsStatus: showsStatus)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: NinaSpace.s) {
                        lead(showsStatus: showsStatus)
                    }
                    stackedLead(showsStatus: showsStatus)
                }
            }
            Spacer(minLength: 0)
            if summary.hasDetails {
                chevron
            }
        }
        .contentShape(.rect)
        .onTapGesture {
            guard summary.hasDetails else { return }
            toggle()
        }
    }

    @ViewBuilder
    private func lead(showsStatus: Bool) -> some View {
        if let chip {
            TodayCoachChip(chip: chip, day: day)
                .alignmentGuide(.coachHeaderFirstRow) { $0[VerticalAlignment.center] }
        }
        if let phase = coach.phaseLine {
            TodayCoachPhaseStatus(line: phase, showsStatus: showsStatus)
        }
        if chip == nil, coach.phaseLine == nil {
            Label("Coach", systemImage: "figure.run")
                .font(NinaFont.cardTitle)
                .labelStyle(.titleAndIcon)
                .frame(minHeight: NinaSpace.pillMinHeight)
        }
    }

    private func stackedLead(showsStatus: Bool) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            lead(showsStatus: showsStatus)
        }
    }

    /// Round 10: narrow and no taller than a pill in the layout, so the day type and the phase fit
    /// on one row next to it on an iPhone; the tap area reaches 8 pt further on every side (and the
    /// whole header opens the card too).
    private var chevron: some View {
        Button {
            toggle()
        } label: {
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .frame(minWidth: TodayCoachCompactCard.chevronWidth, minHeight: NinaSpace.pillMinHeight)
                .contentShape(Rectangle().inset(by: -8))
        }
        .ninaPressable()
        .accessibilityLabel(isExpanded ? "Hide coach details" : "Show coach details")
        .help(isExpanded ? "Hide coach details" : "Show coach details")
    }

    private func toggle() {
        let next = !isExpanded
        NinaMotion.animate(NinaMotion.settle, reduceMotion: reduceMotion) {
            if app.launch.isDemo {
                demoExpanded = next
            } else {
                storedExpanded = next
            }
        }
    }

    // MARK: Collapsed

    /// The second line: what waits, the next check, all done, or on track.
    @ViewBuilder
    private func nextLine(_ summary: CoachCardSummary) -> some View {
        switch summary.next {
        case .due(let due):
            dueLine(due)
        case .check(let item, let more):
            HStack(spacing: NinaSpace.s) {
                TodayCoachPill(item: item, day: day, flash: nil)
                if more > 0 {
                    Button("+\(more) more") { toggle() }
                        .ninaLink()
                        .font(NinaFont.pill)
                        .accessibilityLabel("\(more) more checks")
                        .accessibilityHint("Shows all of today's checks")
                }
                Spacer(minLength: 0)
            }
        case .allDone:
            HStack(spacing: NinaSpace.s) {
                AllDonePill(celebrates: false)
                Spacer(minLength: 0)
                askLink(summary)
            }
        case .onTrack:
            HStack(spacing: NinaSpace.s) {
                StatusPill(tone: .onTrack, text: "On track")
                Spacer(minLength: 0)
                askLink(summary)
            }
        case .none:
            EmptyView()
        }
    }

    /// "◷ Check-in due      Open": the button opens the sheet, or the card in place when its
    /// buttons change the plan.
    private func dueLine(_ due: CoachCardSummary.Due) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.s) {
                dueText(due)
                Spacer(minLength: NinaSpace.s)
                dueButton(due)
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                dueText(due)
                dueButton(due)
            }
        }
    }

    private func dueText(_ due: CoachCardSummary.Due) -> some View {
        Label {
            Text(due.text)
                .font(NinaFont.rowDetail.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: TodayCoachCompactCard.symbol(due.kind))
                .foregroundStyle(NinaColor.accent)
        }
    }

    private func dueButton(_ due: CoachCardSummary.Due) -> some View {
        Button(due.button) {
            if let action = due.action {
                app.perform(action, on: day, card: coach.board.card)
            } else {
                toggle()
            }
        }
        .ninaCardAction()
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .accessibilityLabel("\(due.text): \(due.button)")
    }

    /// The waiting card's symbol (as on its own card).
    static func symbol(_ kind: CoachBoard.Card.Kind) -> String {
        switch kind {
        case .phaseStart: "flag.fill"
        case .phaseEnd: "flag.checkered"
        case .review: "magnifyingglass"
        case .checkIn: "checklist"
        case .baseline: "ruler"
        case .welcomeBack: "hand.wave.fill"
        case .pauseCheck: "pause.circle"
        }
    }

    /// "✦ Ask Nina" next to a quiet line, while Ask Nina is on.
    @ViewBuilder
    private func askLink(_ summary: CoachCardSummary) -> some View {
        if app.asksNina, !app.isSandbox {
            Button {
                askNina(summary)
            } label: {
                Label("Ask Nina", systemImage: "sparkles")
                    .font(NinaFont.pill)
            }
            .ninaLink()
            .accessibilityHint("Opens Ask Nina with a question about your plan")
        }
    }

    // MARK: Open

    private func details(_ summary: CoachCardSummary) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if let average = coach.weekAverageText {
                HStack(spacing: NinaSpace.xs) {
                    // With its unit, as on the summary card.
                    Text("\(average) kcal")
                        .font(NinaFont.note)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(average.replacingOccurrences(of: "Week avg", with: "Week average") + " kilocalories")
                    let note = TodayInfo.footnotes(weekAverage: true, proteinMeals: false)
                    InfoButton(note.title, note.text)
                }
            }
            if day >= app.today, !coach.board.strip.isEmpty || coach.allChecksDone {
                // Its own hairline on top.
                TodayCoachChecks(day: day, input: coach.stripInput)
            }
            if day == app.today, let card = coach.board.card {
                Divider()
                TodayCoachCard(card: card, day: day, targets: coach.cardTargets, inline: true)
            }
            Divider()
            footer(summary)
        }
    }

    /// Ask Nina (with the coach's question first) and Body progress.
    private func footer(_ summary: CoachCardSummary) -> some View {
        HStack(spacing: NinaSpace.s) {
            if app.asksNina, !app.isSandbox {
                Button {
                    askNina(summary)
                } label: {
                    NinaButtonLabel("Ask Nina", symbol: "sparkles")
                }
                .ninaCardAction()
                .accessibilityHint("Opens Ask Nina with a question about your plan")
            }
            Spacer(minLength: 0)
            Button {
                app.showProgress(.body)
            } label: {
                Label("Body Progress", systemImage: "chevron.right")
                    .labelStyle(TrailingIconLabelStyle())
            }
            .ninaLink()
            .accessibilityHint("Opens your phases, check-ins and measurements")
        }
    }

    /// Ask Nina with the coach's question as the chat's first suggestion: a fresh chat unless an
    /// answer is still on its way.
    private func askNina(_ summary: CoachCardSummary) {
        AskNinaLead.shared.offer(summary.askPrompt, day: app.today)
        let ask = AskNina.current(app)
        ask.loadIfNeeded(today: app.today)
        if !ask.isRunning, !ask.chat.isEmpty || !ask.chat.pendingNotes.isEmpty { ask.newChat() }
        app.askNina()
    }
}

/// "Body Progress ›": the symbol after the title.
private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: NinaSpace.xs) {
            configuration.title
            configuration.icon
                .font(.footnote.weight(.semibold))
        }
    }
}

// MARK: - Ask Nina's first suggestion

/// The question the coach card hands to Ask Nina: the chat's welcome lists it first (that day only,
/// until it is asked). Memory only.
@MainActor
@Observable
final class AskNinaLead {
    static let shared = AskNinaLead()

    private(set) var text: String?
    private(set) var day: DayKey?

    func offer(_ text: String, day: DayKey) {
        self.text = text
        self.day = day
    }

    /// The suggestion for a new chat today; nil without one.
    func suggestion(today: DayKey) -> String? {
        guard let text, day == today else { return nil }
        return text
    }

    /// Asked (or another question went first): gone.
    func clear() {
        text = nil
        day = nil
    }
}
