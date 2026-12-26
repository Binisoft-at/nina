import SwiftUI
import BinisoftKit
import NinaCore

/// Reading the nutrition score for the screens (round 10): the store's read
/// (`Shared/Store/NinaStore+NutritionScore.swift`: off the main thread for a saved store, today
/// never from a cache) with the app's settings and clock – in the demo the fixed time of day, so
/// the screenshots don't change with the CI Mac's clock. Only Nina's own data, never Apple Health.
@MainActor
enum NutritionScoreData {
    /// Settings → Show nutrition score (all devices, `SyncedSettings.nutritionScore`).
    static func isOn(_ app: AppModel) -> Bool {
        app.settings.synced.nutritionScore
    }

    /// Read again when the diary changes, the day moves on or another day is asked for.
    static func key(_ app: AppModel, day: DayKey) -> String {
        "\(app.dataVersion)-\(app.today.rawValue)-\(day.rawValue)"
    }

    /// The scores from `first` through `last`.
    static func scores(_ app: AppModel, from first: DayKey, through last: DayKey) async -> [DayKey: NutritionScore] {
        guard first <= last else { return [:] }
        let store = app.store
        let raw = await NutritionScoreRead.raw(container: app.container, inMemory: app.isSandbox || app.launch.isDemo,
                                               from: first, through: last, calendar: store.calendar)
        return store.nutritionScores(raw, from: first, through: last, settings: app.settings, now: app.now)
    }

    /// One day's score (a day the read has nothing for: nothing logged, or still ahead).
    static func score(_ app: AppModel, day: DayKey) async -> NutritionScore {
        let scores = await scores(app, from: day, through: day)
        return scores[day] ?? fallback(app, day: day)
    }

    /// The day's score and its week (Monday to Sunday, the days up to today).
    static func dayAndWeek(_ app: AppModel, day: DayKey) async -> (score: NutritionScore, week: NutritionWeek) {
        let calendar = app.store.calendar
        let monday = day.startOfWeek(calendar: calendar)
        let last = max(day, min(monday.adding(days: 6, calendar: calendar), app.today))
        let scores = await scores(app, from: monday, through: last)
        let week = NutritionScoreGlue.week(containing: day, scores: scores, today: app.today, calendar: calendar)
        return (scores[day] ?? fallback(app, day: day), week)
    }

    private static func fallback(_ app: AppModel, day: DayKey) -> NutritionScore {
        NutritionScore(state: day > app.today ? .notScored(.dayAhead) : day == app.today ? .notYet : .notScored(.nothingLogged))
    }
}

/// One score row: the ring, "Nutrition score 74 · Good" (or why there is none) and the part with
/// the most room. On Your day's card and detail and on Insights' card.
struct NutritionScoreRowView: View {
    let row: NutritionScoreDisplay.Row
    /// "Yesterday" over the title (Insights names the day; Your day already does).
    var dayTitle: String?
    /// A chevron at the end: the row opens the score's sheet.
    var showsChevron = true

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 40

    /// Grows with the text, up to 64 pt: at the largest sizes the words keep the room.
    private var shownRingSize: CGFloat { min(ringSize, 64) }

    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.m) {
            ScoreRing(row.ring)
                .frame(width: shownRingSize, height: shownRingSize)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                if let dayTitle {
                    Text(dayTitle)
                        .font(NinaFont.label)
                        .foregroundStyle(.secondary)
                }
                Text(row.title)
                    .font(row.isQuiet ? NinaFont.rowDetail : NinaFont.cardTitle)
                    .foregroundStyle(row.isQuiet ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = row.detail {
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(NinaFont.label)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((dayTitle.map { $0 + ". " } ?? "") + row.spoken)
    }
}

/// The sheet's top: the big ring, the band and what the number is, the week, the most room and –
/// without a score because too little is logged – "Add What's Missing".
struct NutritionScoreHeaderView: View {
    let header: NutritionScoreDisplay.Header
    let dayTitle: String
    let weekLine: String?
    /// "Add What's Missing"; nil on a day Log Food can't log to (more than 30 days back).
    let onLog: (() -> Void)?

    @ScaledMetric(relativeTo: .largeTitle) private var ringSize: CGFloat = 112
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.m) {
                    ring
                    words
                }
            } else {
                HStack(alignment: .center, spacing: NinaSpace.l) {
                    ring
                    words
                }
            }
            if let room = header.room {
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(NutritionScoreCopy.roomTitle)
                        .font(NinaFont.label)
                        .foregroundStyle(.secondary)
                    Text(room)
                        .font(NinaFont.rowDetail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(NinaSpace.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(NinaColor.accent.opacity(0.10), in: .rect(cornerRadius: NinaRadius.inner))
                .accessibilityHidden(true) // the header's spoken text names it
            }
            if header.offersLog, let onLog {
                Button(action: onLog) {
                    // Not a Label: in a list row its icon takes the tint – the fill itself – and
                    // vanished. White on `actionFill` (6.49 : 1 light, 4.72 dark), icon and words.
                    NinaButtonLabel(NutritionScoreCopy.addMissing, symbol: "plus")
                        .foregroundStyle(Color.white)
                }
                .buttonStyle(.borderedProminent)
                .tint(NinaColor.actionFill)
            }
        }
        .padding(.vertical, NinaSpace.s)
    }

    private var ring: some View {
        ScoreRing(header.ring)
            .frame(width: ringSize, height: ringSize)
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text(dayTitle)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            Text(header.title)
                .font(NinaFont.metricL)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(header.lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let weekLine {
                weekText(weekLine)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dayTitle + ". " + header.spoken + (weekLine.map { " " + $0 + "." } ?? ""))
    }

    /// "Week score 94 · Excellent · 4 of 4 days scored" on one line where it fits; otherwise each
    /// part on its own line ("Week score 94 · Excellent" / "4 of 4 days scored"), so a wrap never
    /// leaves a "·" at a line's end.
    private func weekText(_ line: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(line)
                .lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(NutritionScoreCopy.weekLineParts(of: line).enumerated()), id: \.offset) { _, part in
                    Text(part)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// A part of the score: its name with an ⓘ (what it looks at, the line for all points, the
/// source), points of its maximum with a bar, what was measured and the tip – or, left out, why.
struct NutritionScorePartRowView: View {
    let row: NutritionScoreDisplay.PartRow

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                HStack(spacing: NinaSpace.xs) {
                    Text(row.title)
                        .font(NinaFont.row)
                        .foregroundStyle(row.isJudged ? Color.primary : Color.secondary)
                    InfoButton(row.title, row.about)
                }
                Spacer(minLength: NinaSpace.s)
                if let points = row.points {
                    Text(points)
                        .font(NinaFont.metricXS)
                        .foregroundStyle(.secondary)
                }
            }
            if let fraction = row.fraction {
                PartBar(fraction: fraction)
                    .accessibilityHidden(true)
            }
            if let value = row.value {
                Text(value)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Vitamins & minerals: which are low and which unknown; Variety: the groups that
            // would add one to the day.
            if let detail = row.detail {
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let tip = row.tip {
                Text(tip)
                    .font(NinaFont.rowDetail)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let reason = row.notJudged {
                Text(NutritionScoreCopy.notJudgedLine(reason))
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, NinaSpace.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.spoken)
    }
}

/// Points earned of a part's points as a thin bar in the accent (no colours per band).
private struct PartBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(NinaColor.ringTrack)
                Capsule()
                    .fill(NinaColor.accent)
                    .frame(width: max(fraction > 0 ? CGFloat(4) : 0, proxy.size.width * CGFloat(fraction)))
            }
        }
        .frame(height: 5)
    }
}

/// The alcohol deduction: "20 g", "−6 points", with its ⓘ.
struct NutritionScoreAlcoholRowView: View {
    let alcohol: NutritionScoreDisplay.Alcohol

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            HStack(spacing: NinaSpace.xs) {
                Text(alcohol.title)
                    .font(NinaFont.row)
                InfoButton(alcohol.title, alcohol.about)
            }
            Spacer(minLength: NinaSpace.s)
            Text(alcohol.amount)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
            Text(alcohol.points)
                .font(NinaFont.metricXS)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(alcohol.spoken)
    }
}
