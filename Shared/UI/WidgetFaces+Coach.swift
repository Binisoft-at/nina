import SwiftUI
import NinaCore

// The Coach widget's faces (round 6, see WidgetFaces.swift): the day type with its kcal, the 7-day
// average with the pace gauge and the status, the weigh-in while it is open, the next body
// measurement and the day's checks. Round 7: a check ticks right on the medium and large faces
// (`WidgetCheckToggle`: on the iPhone without opening Nina, elsewhere nina://check/<id>); the
// weigh-in and a measurement open Nina (nina://weigh, nina://measure, nina://progress). The large
// face, the round face and the trend line are in WidgetFaces+CoachLarge.swift.

/// What a Coach face shows, from the snapshot as the widget shows it at one moment.
struct CoachFaceText {
    let shown: CoachSnapshot.Shown

    /// Numbers with the person's decimal separator and fixed decimals ("74,6").
    static func number(_ value: Double, _ decimals: Int) -> String {
        guard value.isFinite else { return "–" }
        return value.formatted(.number.precision(.fractionLength(max(0, decimals))))
    }

    /// "Paused", "Gym", "Coach" without a day type.
    var dayName: String {
        if shown.isPaused { return "Paused" }
        return shown.dayType?.name ?? "Coach"
    }

    /// "🏋️ Gym" in colour; the name alone where emoji can't show.
    func dayLabel(_ mode: WidgetFaceMode) -> String {
        if shown.isPaused { return "Paused" }
        guard let dayType = shown.dayType else { return "Coach" }
        return mode.isFullColor ? dayType.label : dayType.name
    }

    /// The day type's symbol (tinted faces), "pause.circle" while paused, else the coach's figure.
    var daySymbol: String {
        if shown.isPaused { return "pause.circle" }
        guard let dayType = shown.dayType else { return "figure" }
        return DayTypeSymbol.symbol(emoji: dayType.emoji, name: dayType.name) ?? DayTypeSymbol.fallback
    }

    /// "2,500 kcal"; nil while paused or without a day type.
    var energy: String? {
        guard !shown.isPaused, let energy = shown.dayType?.energy else { return nil }
        return Fmt.number(energy.rounded(), decimals: 0) + " kcal"
    }

    /// "74.6"; nil without an average.
    var average: String? {
        shown.weight?.average.map { CoachFaceText.number($0, 1) }
    }

    /// "+0.15 kg/wk · In range".
    var status: String? {
        shown.weight?.statusText(number: CoachFaceText.number)
    }

    /// "+0.15 kg/wk"; nil without a rate.
    var rate: String? {
        shown.weight?.rateText(number: CoachFaceText.number)
    }

    /// The status's word: "In range", "Slower than planned"; nil without one.
    var word: String? {
        shown.weight?.word
    }

    /// The word for a narrow face: "In range", "Slower" (`PaceSymbol.shortLabel`); nil without one.
    var shortWord: String? {
        PaceSymbol.shortWord(shown.weight?.word)
    }

    /// "+0.15 kg/wk · Slower": the status with the short word; nil without both.
    var shortStatus: String? {
        let parts = [rate, shortWord].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The status's state (the app's colours): on track, outside the plan, off track, neither.
    var tone: NinaTone {
        switch shown.weight?.tone ?? .neutral {
        case .good: .onTrack
        case .watch: .outside
        case .alert: .alert
        case .neutral: .neutral
        }
    }

    /// The state's symbol, the same as on Today and the watch (NinaCore `PaceSymbol`): slower than
    /// planned is the tortoise, faster the hare – never an arrow that reads as gaining or losing.
    var toneSymbol: String {
        PaceSymbol(word: shown.weight?.word)?.symbol ?? tone.symbol
    }

    /// The pace gauge's corridor; nil without a running phase with a rate range.
    var pace: CoachSnapshot.Pace? {
        shown.isPaused ? nil : shown.weight?.pace
    }

    /// The one thing to do next: "Weigh in this morning", "Waist · today", "Checks: 2 of 4 done".
    var nextLine: String? {
        if !shown.isSetUp { return "Set up your plan in Nina" }
        if shown.needsWeighIn { return "Weigh in this morning" }
        if let measurement = shown.measurement, measurement.isDue(on: shown.day) { return shown.measurementLine() }
        if shown.isOutdated { return "Open Nina for today" }
        if let checks = shown.checksText { return "Checks: " + checks.lowercased() }
        return shown.measurementLine()
    }

    /// `nextLine` for a narrow face: a measurement as its name over its day ("Narrow waist" /
    /// "today"), everything else as one part.
    var nextParts: (title: String, detail: String?)? {
        guard let line = nextLine else { return nil }
        if let measurement = shown.measurement, line == shown.measurementLine() {
            return (measurement.title, shown.measurementWhen())
        }
        return (line, nil)
    }

    var nextSymbol: String {
        if !shown.isSetUp { return "list.bullet.clipboard" }
        if shown.needsWeighIn { return "scalemass" }
        if let measurement = shown.measurement, measurement.isDue(on: shown.day) { return measurement.symbol }
        if shown.isOutdated { return "arrow.clockwise" }
        if !shown.checks.isEmpty { return shown.openChecks.isEmpty ? "checkmark.circle.fill" : "checklist" }
        return shown.measurement?.symbol ?? "figure"
    }

    /// The weigh-in while it is open and a measurement that is due (a measurement ahead too on a
    /// day without checks): lines that open Nina there.
    var bodyRows: [CoachFaceRow] {
        guard shown.isSetUp, !shown.isPaused, !shown.isOutdated else { return [] }
        var rows: [CoachFaceRow] = []
        if shown.needsWeighIn {
            rows.append(CoachFaceRow(id: "weighIn", symbol: "scalemass", emoji: "", title: "Weigh in", detail: "this morning",
                                     link: .weighIn, isBody: true))
        }
        if let measurement = shown.measurement, measurement.isDue(on: shown.day) || shown.checks.isEmpty {
            rows.append(CoachFaceRow(id: "measure", symbol: measurement.symbol, emoji: "", title: measurement.title,
                                     detail: shown.measurementWhen(), link: .measure(measurement.kind), isBody: true))
        }
        return rows
    }

    /// What a face with `slots` lines lists: the body lines first, then the checks to tick (open
    /// ones first when they don't all fit, `CoachSnapshot.Shown.checkRows`).
    func faceRows(slots: Int) -> (body: [CoachFaceRow], checks: [CoachSnapshot.Check]) {
        let body = Array(bodyRows.prefix(max(0, slots)))
        guard shown.isSetUp, !shown.isPaused, !shown.isOutdated else { return (body, []) }
        return (body, shown.checkRows(slots: slots - body.count))
    }

    /// Under the lines: "+2 more · 1 of 5 done", "Open Nina for today's checks", the plan's set-up;
    /// nil when every check shows (their ticks say it). `checks`: how many checks show.
    func rowsSummary(showingChecks checks: Int, rows: Int) -> String? {
        if !shown.isSetUp { return "Set up your plan in Nina to see your day type, checks and measurements here." }
        if shown.isPaused { return "Coaching is paused – nothing to tick off." }
        if shown.isOutdated { return "Open Nina for today's checks." }
        guard !shown.checks.isEmpty else { return rows == 0 ? "Nothing open today." : nil }
        let hidden = shown.checks.count - checks
        guard hidden > 0 else { return nil }
        return "+\(hidden) more · \(shown.checksText ?? "")"
    }

    /// "Gym · 74.6 kg".
    func rectangularHeader(_ mode: WidgetFaceMode) -> String {
        guard let average else { return dayLabel(mode) }
        return "\(dayLabel(mode)) · \(average) kg"
    }

    /// "🏋️ Gym · 74.6 kg · Slower" (the short word: the line is narrow).
    func inline(_ mode: WidgetFaceMode) -> String {
        inlineLines(mode).full
    }

    /// The inline line, longest first, for the face to show the first that fits (a watch face's
    /// inline slot is far narrower than the Lock Screen's): "🏋️ Gym · 74.6 kg · Slower"; without
    /// the day type's name, its emoji (the symbol in front on a tinted face) standing for it:
    /// "🏋️ 74.6 kg · Slower"; the weight alone: "🏋️ 74.6 kg".
    func inlineLines(_ mode: WidgetFaceMode) -> (full: String, short: String, shortest: String) {
        let word = shown.isPaused ? nil : shortWord
        let weight = average.map { "\($0) kg" }
        let full = ([dayLabel(mode)] + [weight, word].compactMap { $0 }).joined(separator: " · ")
        guard !shown.isPaused, let weight else { return (full, full, full) }
        let emoji = mode.isFullColor ? (shown.dayType?.emoji ?? "") : ""
        let lead = emoji.isEmpty ? "" : emoji + " "
        let short = lead + [weight, word].compactMap { $0 }.joined(separator: " · ")
        return (full, short, lead + weight)
    }

    /// What a tap on the whole widget opens (the rows have their own links).
    var primaryURL: URL { WidgetFace.url(shown.primary) }
}

/// One tappable line of the medium face: the weigh-in, the next measurement or an open check.
struct CoachFaceRow: Identifiable {
    let id: String
    let symbol: String
    let emoji: String
    let title: String
    let detail: String?
    let link: CoachSnapshot.Link
    /// A body item (weigh-in, tape): the body colour.
    let isBody: Bool
}

/// The Coach widget. `isEmpty`: the app hasn't written a snapshot yet.
struct CoachFace: View {
    let shown: CoachSnapshot.Shown
    let family: WidgetFaceFamily
    var mode: WidgetFaceMode = .fullColor
    var isEmpty: Bool = false

    init(shown: CoachSnapshot.Shown, family: WidgetFaceFamily, mode: WidgetFaceMode = .fullColor, isEmpty: Bool = false) {
        self.shown = shown
        self.family = family
        self.mode = mode
        self.isEmpty = isEmpty
    }

    private var text: CoachFaceText { CoachFaceText(shown: shown) }

    var body: some View {
        face
            .faceSurface()
    }

    @ViewBuilder
    private var face: some View {
        if isEmpty {
            CoachEmptyFace(family: family)
        } else {
            switch family {
            case .medium:
                CoachMediumFace(text: text, mode: mode)
            case .large:
                CoachLargeFace(text: text, mode: mode)
            case .circular:
                CoachCircularFace(text: text, mode: mode)
            case .rectangular:
                CoachRectangularFace(text: text, mode: mode)
            case .inline:
                CoachInlineFace(text: text, mode: mode)
            case .small:
                CoachSmallFace(text: text, mode: mode)
            }
        }
    }
}

/// "🏋️ Gym" over "2,500 kcal".
struct CoachDayHeader: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .font(.footnote.weight(.semibold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .faceAccentable()
            if let energy = text.energy {
                Text(energy)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var title: some View {
        if mode.isFullColor {
            Text(text.dayLabel(mode))
        } else {
            HStack(spacing: NinaSpace.xs) {
                Image(systemName: text.daySymbol)
                Text(text.dayLabel(mode))
            }
        }
    }
}

/// The 7-day average, big, the pace gauge (medium) and the status: "✓ In range" (the state's
/// symbol in its colour, the words white).
struct CoachAverageBlock: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode
    let showsGauge: Bool

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            if let average = text.average {
                number(average)
                Text("7-day average")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(secondary)
            }
            if showsGauge, let pace = text.pace, text.average != nil {
                PaceGauge(rate: text.shown.weight?.rate, corridor: pace.corridor, planned: pace.planned, tone: text.tone,
                          style: .compact, surface: mode.isFullColor ? NinaColor.forest : Color.clear)
                    .padding(.vertical, NinaSpace.xxs)
                    .faceAccentable()
            }
            status
        }
    }

    private func number(_ average: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
            Text(average)
                .font(NinaFont.hero(26))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .privacySensitive()
            Text("kg")
                .font(NinaFont.unit)
                .foregroundStyle(secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("7-day average \(average) kilograms")
    }

    /// The rate and the word on lines of their own, both next to the symbol ("↘ +0.11 kg/wk" /
    /// "Slower than planned"), so neither wraps under the arrow.
    @ViewBuilder
    private var status: some View {
        if text.status != nil {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Image(systemName: text.toneSymbol)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.symbol(text.tone) : Color.primary)
                VStack(alignment: .leading, spacing: 0) {
                    if let rate = text.rate {
                        statusLine(rate)
                    }
                    if let word = text.word {
                        statusLine(word)
                    }
                }
            }
            .font(.caption2.weight(.semibold))
            .accessibilityElement(children: .combine)
        } else if text.average == nil {
            Text(text.shown.isSetUp ? "Weigh in a few mornings to see your average." : "Your coach plan lives in Nina.")
                .font(.caption2)
                .foregroundStyle(secondary)
                .lineLimit(3)
        }
    }

    private func statusLine(_ line: String) -> some View {
        Text(line)
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .privacySensitive()
    }
}

/// "⚖︎ Weigh in this morning": the next thing to do; a measurement as its name over its day.
struct CoachNextLabel: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        if let next = text.nextParts {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Image(systemName: text.nextSymbol)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(next.title)
                        .foregroundStyle(Color.primary)
                        .lineLimit(next.detail == nil ? 2 : 1)
                        .minimumScaleFactor(0.8)
                    if let detail = next.detail {
                        Text(detail)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .font(.caption.weight(.medium))
            .accessibilityElement(children: .combine)
        }
    }
}

/// Home Screen, small: the day type, the average and status, what's next.
private struct CoachSmallFace: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            CoachDayHeader(text: text, mode: mode)
            Spacer(minLength: NinaSpace.xxs)
            CoachAverageBlock(text: text, mode: mode, showsGauge: false)
            Spacer(minLength: NinaSpace.xxs)
            CoachNextLabel(text: text, mode: mode)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Home Screen, medium: the summary and the pace on the left, the day's lines on the right – the
/// weigh-in and a measurement open Nina, a check ticks right here.
private struct CoachMediumFace: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.l) {
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                CoachDayHeader(text: text, mode: mode)
                Spacer(minLength: NinaSpace.xs)
                CoachAverageBlock(text: text, mode: mode, showsGauge: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            CoachRowsColumn(text: text, mode: mode, slots: 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// The weigh-in and measurement lines (links), the checks (toggles) and what didn't fit.
struct CoachRowsColumn: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode
    /// Lines with room: 3 on the medium face, more on the large one.
    let slots: Int

    var body: some View {
        let rows = text.faceRows(slots: slots)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(rows.body) { (row: CoachFaceRow) in
                Link(destination: WidgetFace.url(row.link)) {
                    CoachFaceRowView(row: row, mode: mode)
                        .frame(minHeight: 32)
                }
            }
            ForEach(rows.checks) { (check: CoachSnapshot.Check) in
                WidgetCheckToggle(check: check, mode: mode)
            }
            if let summary = text.rowsSummary(showingChecks: rows.checks.count, rows: rows.body.count) {
                // Alone in the column without a plan: room for the whole sentence.
                Text(summary)
                    .font(.caption2)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                    .lineLimit(rows.body.isEmpty && rows.checks.isEmpty ? 4 : 2)
                    .padding(.top, NinaSpace.xxs)
            }
            Spacer(minLength: 0)
        }
    }
}

/// "○ 💊 Creatine / 3–5 g", "📏 Waist / today".
struct CoachFaceRowView: View {
    let row: CoachFaceRow
    let mode: WidgetFaceMode

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            icon
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(row.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                if let detail = row.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Nina")
    }

    @ViewBuilder
    private var icon: some View {
        if mode.isFullColor, !row.emoji.isEmpty {
            Text(row.emoji)
                .font(.caption)
        } else {
            Image(systemName: row.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(iconColor)
                .faceAccentable()
        }
    }

    private var iconColor: Color {
        guard mode.isFullColor else { return Color.primary }
        return row.isBody ? NinaColor.body : ForestStyle.brand
    }
}

/// Lock Screen, rectangular: "🏋️ Gym · 74.6 kg" / "+0.15 kg/wk · In range" ("+0.11 kg/wk · Slower"
/// where the whole status doesn't fit) / "Weigh in this morning".
private struct CoachRectangularFace: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            header
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .privacySensitive()
                .faceAccentable()
            if let status = text.status {
                // The whole status where it fits, else the short word: "+0.11 kg/wk · Slower".
                let short = text.shortStatus ?? status
                ViewThatFits(in: .horizontal) {
                    statusLine(status)
                    statusLine(short)
                    statusLine(text.shortWord ?? short)
                }
                .font(.caption)
                .privacySensitive()
            }
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusLine(_ line: String) -> some View {
        Text(line)
            .lineLimit(1)
    }

    /// The day's checks as dots ("●●○○ 2/4 checks") once the weigh-in is done – a measurement
    /// due takes their place once they are all ticked (as on the round face); else the next thing.
    @ViewBuilder
    private var footer: some View {
        let shown = text.shown
        let measureDue = shown.measurement?.isDue(on: shown.day) ?? false
        if shown.isSetUp, !shown.isPaused, !shown.isOutdated, !shown.needsWeighIn, !shown.checks.isEmpty,
           !shown.openChecks.isEmpty || !measureDue {
            CoachCheckDots(shown: shown, mode: mode)
        } else if let next = text.nextLine {
            Text(next)
                .font(.caption2)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var header: some View {
        if mode.isFullColor {
            Text(text.rectangularHeader(mode))
        } else {
            HStack(spacing: NinaSpace.xs) {
                Image(systemName: text.daySymbol)
                Text(text.rectangularHeader(mode))
            }
        }
    }
}

/// Lock Screen and watch face, inline: "Gym · 74.6 kg · Slower" with the day type's symbol – or
/// the first shorter line that fits the slot whole ("🎾 67.1 kg · Slower", "🎾 67.1 kg"), never one
/// cut off at the end.
private struct CoachInlineFace: View {
    let text: CoachFaceText
    let mode: WidgetFaceMode

    var body: some View {
        let lines = text.inlineLines(mode)
        ViewThatFits(in: .horizontal) {
            line(lines.full)
            line(lines.short)
            line(lines.shortest)
        }
        .privacySensitive()
    }

    @ViewBuilder
    private func line(_ words: String) -> some View {
        if mode.isFullColor {
            Text(words)
                .lineLimit(1)
        } else {
            Label(words, systemImage: text.daySymbol)
                .lineLimit(1)
        }
    }
}

/// Before the app wrote anything.
private struct CoachEmptyFace: View {
    let family: WidgetFaceFamily

    var body: some View {
        switch family {
        case .inline:
            Text("Open Nina")
        case .circular:
            ZStack {
                AccessoryWidgetBackdrop()
                Image(systemName: "figure")
                    .font(.title3.weight(.semibold))
                    .faceAccentable()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Coach. Open Nina once to fill this in.")
        case .rectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Coach")
                    .font(.headline)
                    .faceAccentable()
                Text("Open Nina once to fill this in.")
                    .font(.caption)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Label("Coach", systemImage: "figure")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ForestStyle.brand)
                    .faceAccentable()
                Text("Open Nina once to fill this in.")
                    .font(.caption)
                    .foregroundStyle(ForestStyle.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
