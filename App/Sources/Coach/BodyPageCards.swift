import SwiftUI
import BinisoftKit
import NinaCore

// The cards of the body page (BodyPage.swift): set-up, due today, the phase (timeline, pace
// gauge, where it leads), body goal, tape tiles, the phases list, check-ins, check adherence and
// the histories. The weight and composition cards with their charts are in BodyPageCharts.swift.
// Round 6: NinaCard everywhere (one ⓘ per card, in its header), the body tint for the body domain.

// MARK: - Set up

/// Without a plan: one card that opens the plan editor, My Plan (which offers "Import from My AI").
struct BodyPageSetupCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        NinaCard("Set up your plan", symbol: "sparkles", tint: NinaColor.body) {
            Text("Add phases, day types and when to measure, and Nina coaches you: a rate to aim for, a weekly check-in and reminders to measure. Type it in yourself, or use “Import from My AI” in My Plan.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                app.present(.plan)
            } label: {
                NinaButtonLabel("Set Up Your Plan", symbol: "list.bullet.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .ninaPrimaryAction()
        }
    }
}

// MARK: - Due today

/// The body items due today (and the week's check-in or a phase review): an icon tile, what and
/// why, and the action's verb on the right ("Measure", "Start"). A tap anywhere on the row acts.
struct BodyPageDueCard: View {
    let items: [BodyPageDue]
    let today: DayKey
    @Environment(AppModel.self) private var app

    var body: some View {
        NinaCard("Due today", symbol: "checklist", tint: NinaColor.body, value: countText) {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                ForEach(items) { (item: BodyPageDue) in
                    if item.id != items.first?.id {
                        Divider()
                    }
                    Button {
                        app.perform(item.action, on: today)
                    } label: {
                        BodyPageDueRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(item.actionTitle)
                }
            }
        }
    }

    /// "2" when more than one thing is due.
    private var countText: String? {
        items.count > 1 ? "\(items.count)" : nil
    }
}

/// One due item: tile · title over the detail · the verb as a tinted capsule. At the accessibility
/// sizes the verb moves under the text.
struct BodyPageDueRow: View {
    let item: BodyPageDue
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.s) {
                    titleLine
                    verb
                }
            } else {
                HStack(spacing: NinaSpace.m) {
                    titleLine
                    Spacer(minLength: NinaSpace.s)
                    verb
                }
            }
        }
        .frame(minHeight: NinaSpace.hitTarget)
        .contentShape(.rect)
    }

    private var titleLine: some View {
        HStack(spacing: NinaSpace.m) {
            NinaIconTile(item.symbol, hue: .body)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(item.title)
                    .font(NinaFont.row)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = item.detail {
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var verb: some View {
        Text(item.actionTitle)
            .font(NinaFont.pill)
            .foregroundStyle(NinaColor.bodyInk)
            .padding(.horizontal, NinaSpace.pillHorizontal)
            .padding(.vertical, NinaSpace.pillVertical)
            .ninaTinted(NinaColor.body, in: Capsule())
            .fixedSize()
            .accessibilityHidden(true)
    }
}

// MARK: - The phase

/// The running (or next) phase: its title with one ⓘ, the status pill and dates, the phases as a
/// timeline with "you are here", the pace gauge (the corridor and your rate) and one sentence on
/// where it leads. A tap opens the phase; while coaching is paused, Resume under it.
struct BodyPagePhaseCard: View {
    let header: BodyPagePhaseHeader
    let timeline: BodyPageTimeline?
    @Environment(AppModel.self) private var app

    var body: some View {
        NinaCard(header.title, symbol: "flag.pattern.checkered", tint: NinaColor.body, info: info) {
            Button {
                app.present(.phase(header.phaseID))
            } label: {
                summary
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the phase")
            if isPaused {
                Button("Resume Coaching", systemImage: "play.fill") {
                    PlanEditorData.resume(app: app)
                }
                .ninaCardAction()
                .buttonBorderShape(.capsule)
            }
        }
    }

    private var isPaused: Bool { app.settings.plan.isPaused(on: app.today) }

    /// The status words and the review weight in one ⓘ.
    private var info: NinaInfo? {
        var parts: [BodyPageInfo] = []
        if let status = header.statusInfo { parts.append(status) }
        if header.checkpointLine != nil { parts.append(BodyPageInfo.reviewWeight) }
        guard !parts.isEmpty else { return nil }
        return BodyPageInfo.combined(parts).ninaInfo
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            NinaFlow(spacing: NinaSpace.s) {
                // The running phase: the pace's own symbol, as on Today and in the check-in (the
                // tortoise for "Slower than planned", never ↗). A phase still ahead: the calendar,
                // as in My Plan (not the hourglass of "still learning").
                StatusPill(tone: header.tone.ninaTone, text: header.status, symbol: header.isActive ? header.paceSymbol : "calendar")
                if let dates = header.dates {
                    Text(dates)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                }
            }
            bar
            if let pace = header.pace {
                PaceGauge(rate: pace.rate, corridor: pace.corridor, planned: pace.planned, tone: gaugeTone(pace))
            }
            if let sentence {
                Text(sentence)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var bar: some View {
        if let timeline, !timeline.segments.isEmpty {
            BodyPagePhaseBar(timeline: timeline)
        } else if let progress = header.progress {
            BodyPageCapsule(progress: progress, tint: NinaColor.body)
        }
    }

    /// The dot's colour: the status's, neutral while the rate is still gathering.
    private func gaugeTone(_ pace: BodyPagePace) -> NinaTone {
        pace.rate == nil ? .neutral : header.tone.ninaTone
    }

    /// "Your rate +0.11 kg a week, so about 68.3 kg at the planned end. Review at 68.6 kg – not
    /// reached by the planned end at this pace." The rate names the gauge's unit (its numbers
    /// carry none); the end weight says it comes from the current pace (the phase sheet's comes
    /// from the planned rate). The goal range ("… kg a week") when the gauge shows no rate: no
    /// gauge, or one still gathering or paused, whose band numbers alone carry no unit either.
    private var sentence: String? {
        var parts: [String] = []
        var paceRate: Double?
        if let pace = header.pace { paceRate = pace.rate }
        if paceRate == nil, let rate = header.rate { parts.append("Goal " + rate) }
        let rateText: String? = paceRate.map { (value: Double) -> String in
            "Your rate " + BodyPageText.signed(value, decimals: 2) + " kg a week"
        }
        let endText: String? = header.projectedEnd.map { (value: Double) -> String in
            "about " + Fmt.kilograms(value) + " at the planned end"
        }
        if let rateText, let endText {
            parts.append(rateText + ", so " + endText)
        } else if let rateText {
            parts.append(rateText)
        } else if let endText {
            parts.append("At this pace, " + endText)
        }
        if let checkpoint = header.checkpointLine { parts.append(checkpoint) }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: ". ") + "."
    }
}

/// The phases as one bar (`PhaseTimeline` without its list), the review window shaded behind it,
/// the goal flag over it and the first and last day under it.
struct BodyPagePhaseBar: View {
    let timeline: BodyPageTimeline
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            // A tap on a segment opens that phase.
            PhaseTimeline(phases: timeline.phases, today: timeline.today, showsList: false,
                          onTap: { (id: String) in app.present(.phase(id)) })
                .background(alignment: .topLeading) {
                    GeometryReader { (proxy: GeometryProxy) in
                        reviewWindow(width: proxy.size.width, height: proxy.size.height)
                    }
                }
                .overlay(alignment: .topLeading) {
                    GeometryReader { (proxy: GeometryProxy) in
                        goalFlag(width: proxy.size.width)
                    }
                    .allowsHitTesting(false)
                }
            HStack {
                Text(timeline.startText)
                Spacer(minLength: NinaSpace.s)
                Text(timeline.endText)
            }
            .font(NinaFont.note)
            .foregroundStyle(.secondary)
        }
    }

    /// When the review weight is likely due, shaded on the bar itself: as tall as the bar (the
    /// timeline's frame is taller, for the today tick and the taps) and rounded like its
    /// segments, so it reads as part of the bar, not as a stray highlight. Explained in the ⓘ
    /// (`BodyPageInfo.reviewWeight`).
    @ViewBuilder
    private func reviewWindow(width: CGFloat, height: CGFloat) -> some View {
        if let review = timeline.review {
            let bar = min(height, PhaseTimeline.barHeight)
            RoundedRectangle(cornerRadius: min(NinaRadius.tile, bar / 2), style: .continuous)
                .fill(NinaColor.body.opacity(0.18))
                .frame(width: max(3, CGFloat(review.upperBound - review.lowerBound) * width), height: bar)
                .offset(x: CGFloat(review.lowerBound) * width, y: (height - bar) / 2)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func goalFlag(width: CGFloat) -> some View {
        if let flag = timeline.goalFlag {
            Image(systemName: "flag.fill")
                .font(.system(size: 10))
                .foregroundStyle(NinaColor.body)
                .offset(x: min(CGFloat(flag) * width, width - 10), y: -8)
                .accessibilityLabel("Goal date")
        }
    }
}

extension BodyPageTimeline {
    /// The segments as the timeline draws them: done, running (with how much of it has passed,
    /// from today's mark) or planned.
    var phases: [PhaseTimeline.Phase] {
        segments.map { (segment: BodyPageSegment) -> PhaseTimeline.Phase in
            PhaseTimeline.Phase(id: segment.id, title: segment.name, detail: segment.dates, start: segment.x0, end: segment.x1,
                                stage: stage(of: segment))
        }
    }

    private func stage(of segment: BodyPageSegment) -> PhaseTimeline.Stage {
        switch segment.state {
        case .done:
            return .done
        case .planned:
            return .planned
        case .active:
            guard let today, segment.x1 > segment.x0 else { return .running(0) }
            return .running(min(max((today - segment.x0) / (segment.x1 - segment.x0), 0), 1))
        }
    }
}

// MARK: - Body goal

/// The long-term goal: lean mass, fat mass and body fat with bars, the weight row and the
/// honest lines.
struct BodyPageGoalCard: View {
    let goal: BodyPageGoal

    var body: some View {
        BodyPageInfoSection(title: "Body goal", symbol: "target", trailing: goal.goalText, about: BodyPageInfo.bodyGoal,
                            tint: NinaColor.body) {
            if goal.card.isEmpty {
                Text(BodyGoalCard.emptyText)
                    .font(NinaFont.row)
                Text("Add a body-fat value, or measure your waist and neck for the tape estimate, to see the lean and fat mass still to go.")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(goal.card.rows) { row in
                    BodyPageGoalRowView(row: row)
                }
            }
            if let weightLine {
                Text(weightLine)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(notes, id: \.self) { note in
                Text(note)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "7-day average 80.2 kg · phase target 82.0 kg (+1.8) · goal 78.0 kg (−2.2)".
    private var weightLine: String? {
        guard let row = goal.weightRow else { return nil }
        var parts = ["Weight " + Fmt.kilograms(row.now)]
        if let toPhase = row.toPhaseTarget {
            parts.append("phase target \(Fmt.kilograms(row.phaseTarget)) (\(BodyPageText.signed(toPhase, decimals: 1)))")
        }
        if let toGoal = row.toLongTerm {
            parts.append("goal \(Fmt.kilograms(row.longTermTarget)) (\(BodyPageText.signed(toGoal, decimals: 1)))")
        }
        return parts.joined(separator: " · ")
    }

    private var notes: [String] {
        var notes: [String] = []
        if let series = goal.seriesTitle, !goal.card.isEmpty { notes.append("Measured with: \(series)") }
        if let caption = goal.card.caption { notes.append(caption) }
        if let honest = goal.honestLine { notes.append(honest) }
        if let outlook = goal.outlook { notes.append("Lean mass usually grows 0.25–0.5 kg a month: \(outlook).") }
        return notes
    }
}

/// One goal row: "Lean mass  +0.6 of +2.1 kg", a bar, start / now / goal.
struct BodyPageGoalRowView: View {
    let row: BodyGoalRow

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.kind.title)
                    .font(NinaFont.row)
                Spacer(minLength: NinaSpace.xs)
                Text(row.text)
                    .font(NinaFont.metricXS)
                    .foregroundStyle(row.isMovedAway ? NinaColor.outsideInk : Color.secondary)
            }
            BodyPageCapsule(progress: row.progress, tint: BodyPageGoalStyle.tint(row.kind))
            Text(numbers)
                .font(NinaFont.note)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.kind.title)
        .accessibilityValue("\(row.text). \(numbers)")
    }

    /// "Start 64.2 · now 64.8 · goal 67.0 kg" (body fat with the method's band).
    private var numbers: String {
        let unit = row.kind.unit
        func value(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(1))) }
        var text = "Start \(value(row.start)) · now \(value(row.now)) · goal \(value(row.target)) \(unit)"
        if let band = row.errorBand {
            text += " (±\(band.formatted(.number.precision(.fractionLength(0...1)))) points)"
        }
        return text
    }
}

/// The colours of the goal rows (Body and Nutrition): lean mass in the body tint, fat mass a calm
/// slate (never a warning), body fat the accent.
enum BodyPageGoalStyle {
    static func tint(_ kind: BodyGoalRow.Kind) -> Color {
        switch kind {
        case .lean: NinaColor.body
        case .fat: NinaColor.under
        case .bodyFat: NinaColor.accent
        }
    }
}

/// With a plan but no long-term goal: opens My Plan on its Long-Term Goal page.
struct BodyPageGoalHint: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        NinaCard("Body goal", symbol: "target", tint: NinaColor.body) {
            Text("Add a long-term goal – a weight and a body fat – to see how much lean and fat mass is still to go.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Add a Goal…", systemImage: "plus") {
                app.present(.planGoal)
            }
            .ninaCardAction()
        }
    }
}

// MARK: - Tape tiles

/// Waist, Chest, Arm, Thigh, Hip (plus Neck): two tiles a row, each with the latest value, the
/// change since the phase start and a sparkline of the latest readings; a tap pushes the site's
/// chart. In a gain phase the gain line ("arm +0.8, chest +1.4 …"), and a link to the baseline table.
struct BodyPageTilesCard: View {
    let tiles: [BodyPageTile]
    let since: DayKey?
    let baseline: [GirthChange]
    let gainLine: String?
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        BodyPageInfoSection(title: "Measurements", symbol: "ruler", trailing: since.map { "since " + Fmt.shortDay($0) },
                            about: about, tint: NinaColor.body) {
            LazyVGrid(columns: columns, spacing: NinaSpace.s) {
                ForEach(tiles) { tile in
                    NavigationLink {
                        BodyDetailsSiteView(site: tile.site, since: since)
                    } label: {
                        BodyPageTileView(tile: tile)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let gainLine {
                Text("This phase: " + gainLine)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !baseline.isEmpty {
                NavigationLink {
                    BodyPageBaselineView(rows: baseline, since: since, gainLine: gainLine)
                } label: {
                    BodyPageLinkRow(title: "Baseline table", detail: "Start, latest and change per site", symbol: "tablecells")
                }
                .buttonStyle(.plain)
            }
            Button("Measure Now", systemImage: "plus") {
                app.measureNow()
            }
            .ninaCardAction()
        }
    }

    /// Two a row; one at the accessibility sizes.
    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: NinaSpace.s), count: count)
    }

    /// Latest value, change and "no clear change" (and Health's waist when the tile shows it).
    private var about: BodyPageInfo {
        BodyPageInfo.tiles(sincePhase: since != nil, hasHealth: tiles.contains { $0.health != nil })
    }
}

/// One tape tile: the site, the value in rounded digits, the change, a sparkline.
struct BodyPageTileView: View {
    let tile: BodyPageTile

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(tile.site.title)
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: NinaSpace.xs)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            MetricText(value: valueText, unit: tile.value == nil ? nil : "cm", font: NinaFont.metricM,
                       numericValue: tile.value)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .bottom, spacing: NinaSpace.s) {
                Text(changeText)
                    .font(NinaFont.note)
                    .foregroundStyle(tile.change?.isClear == true ? NinaColor.bodyInk : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if tile.history.count >= 2 {
                    BodyPageSparkline(values: tile.history)
                        .stroke(NinaColor.body, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 52, height: 20)
                        .accessibilityHidden(true)
                }
            }
            if let health = tile.health {
                Label {
                    Text(health.text)
                } icon: {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                }
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaInner()
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.site.title)
        .accessibilityValue([valueText, changeText, tile.health?.text].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint("Shows the chart")
    }

    /// "84.0" (the unit is set smaller after it), "–" before the first reading.
    private var valueText: String {
        tile.value.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "–"
    }

    private var changeText: String {
        if let text = tile.changeText { return text }
        return tile.value == nil ? "Not measured yet" : "First reading"
    }
}

/// A sparkline through `values` (oldest first), scaled to the frame; flat values draw a level line.
struct BodyPageSparkline: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count >= 2, let low = values.min(), let high = values.max() else { return path }
        let span = high - low
        let step = rect.width / CGFloat(values.count - 1)
        for (index, value) in values.enumerated() {
            let share = span > 0 ? (value - low) / span : 0.5
            let point = CGPoint(x: rect.minX + CGFloat(index) * step, y: rect.maxY - CGFloat(share) * rect.height)
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}

// MARK: - Phases list

/// Every phase with its dates, rate and state; a tap opens it, "Add Phase" adds one. The bar
/// (with the review window and the goal flag) only when the phase card above doesn't show it.
struct BodyPageTimelineCard: View {
    let timeline: BodyPageTimeline
    var showsBar: Bool = true
    @Environment(AppModel.self) private var app

    var body: some View {
        BodyPageInfoSection(title: "Phases", symbol: "flag.2.crossed", about: about, tint: NinaColor.body) {
            if showsBar, !timeline.segments.isEmpty {
                BodyPagePhaseBar(timeline: timeline)
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                ForEach(timeline.rows) { row in
                    Button {
                        app.present(.phase(row.id))
                    } label: {
                        BodyPagePhaseRowView(row: row)
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Add Phase", systemImage: "plus") {
                app.present(.phase(nil))
            }
            .ninaLink()
        }
    }

    /// The phases, and the shaded review window when the bar shows one.
    private var about: BodyPageInfo {
        guard timeline.review != nil, !timeline.segments.isEmpty else { return BodyPageInfo.phases }
        let window = BodyPageInfo(title: "Shaded window",
                                  text: "When you'd reach the review weight at the ends of your rate range.")
        return BodyPageInfo.combined([BodyPageInfo.phases, window])
    }
}

/// A phase in the list: the goal's symbol, name, dates and rate, the state as a pill.
struct BodyPagePhaseRowView: View {
    let row: BodyPagePhaseRow
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            Image(systemName: BodyPageStyle.symbol(row.goal))
                .font(.caption)
                .foregroundStyle(BodyPageStyle.color(row.goal))
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(row.name)
                    .font(NinaFont.row)
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if typeSize.isAccessibilitySize {
                    pill
                }
            }
            Spacer(minLength: NinaSpace.s)
            if !typeSize.isAccessibilitySize {
                pill
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: NinaSpace.hitTarget)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var pill: some View {
        StatusPill(tone: row.state == .active ? .body : .neutral, text: row.state.title, symbol: stateSymbol)
            .fixedSize()
    }

    private var stateSymbol: String {
        switch row.state {
        case .active: "figure.strengthtraining.traditional"
        case .planned: "calendar"
        case .done: "checkmark.circle.fill"
        }
    }

    private var detail: String {
        [row.dates, row.detail].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Check-ins

/// The saved check-ins (week, verdict, Δ kcal, applied); a tap opens that week's check-in.
struct BodyPageCheckInsCard: View {
    let checkIns: [BodyPageCheckIn]
    @Environment(AppModel.self) private var app

    private static let shown = 5

    var body: some View {
        BodyPageInfoSection(title: "Check-ins", symbol: "checklist",
                            about: BodyPageInfo.checkIns(confirmChecks: app.settings.plan.adjust.confirmChecks),
                            tint: NinaColor.body) {
            if checkIns.isEmpty {
                Text("Your weekly check-ins show up here: how the week went, your rate and any change to your calories.")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                ForEach(Array(checkIns.prefix(BodyPageCheckInsCard.shown))) { checkIn in
                    Button {
                        app.present(.checkIn(checkIn.week))
                    } label: {
                        BodyPageCheckInRow(checkIn: checkIn)
                    }
                    .buttonStyle(.plain)
                }
            }
            if checkIns.count > BodyPageCheckInsCard.shown {
                NavigationLink {
                    BodyDetailsCheckInsView()
                } label: {
                    BodyPageLinkRow(title: "All check-ins", detail: "\(checkIns.count) weeks", symbol: "list.bullet")
                }
                .buttonStyle(.plain)
            }
            Button("Check In", systemImage: "checkmark.circle") {
                app.present(.checkIn(app.currentCheckInWeek))
            }
            .ninaCardAction()
        }
    }
}

/// "Week of 7 Jan", "avg 74.6 kg · +0.18 kg a week · +100 kcal · Applied" and the verdict pill
/// (under the text when it doesn't fit beside it).
struct BodyPageCheckInRow: View {
    let checkIn: BodyPageCheckIn

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.s) {
                text
                Spacer(minLength: NinaSpace.s)
                pill
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                text
                pill
            }
        }
        .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(checkIn.title)
                .font(NinaFont.row)
                .foregroundStyle(.primary)
            Text(checkIn.detail)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var pill: some View {
        StatusPill(tone: checkIn.tone.ninaTone, text: checkIn.verdict)
            .fixedSize()
    }
}

/// One line of check adherence: "Creatine 26 of 28 days" (the last 28 days, or since the plan
/// was set up).
struct BodyPageChecksCard: View {
    let checks: BodyPageChecks

    var body: some View {
        NinaCard("Daily checks", symbol: "pills", value: checks.period) {
            Text(checks.line)
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Histories

/// "All weigh-ins" and "All measurements".
struct BodyPageHistoryCard: View {
    let measurementCount: Int

    var body: some View {
        NinaCard("History", symbol: "clock.arrow.circlepath", tint: NinaColor.body) {
            NavigationLink {
                WeightView()
            } label: {
                BodyPageLinkRow(title: "All weigh-ins", detail: "Edit or delete, Apple Health included", symbol: "scalemass.fill")
            }
            .buttonStyle(.plain)
            Divider()
            NavigationLink {
                BodyDetailsMeasurementsView()
            } label: {
                BodyPageLinkRow(title: "All measurements", detail: measurementDetail, symbol: "ruler")
            }
            .buttonStyle(.plain)
        }
    }

    private var measurementDetail: String {
        switch measurementCount {
        case 0: "Tape and body fat"
        case 1: "1 record"
        default: "\(measurementCount) records"
        }
    }
}
