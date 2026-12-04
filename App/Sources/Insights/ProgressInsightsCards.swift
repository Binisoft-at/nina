import SwiftUI
import BinisoftKit
import NinaCore

// The coach cards of Insights (Progress → Nutrition): protein meals in the Macros card, the
// average by day type and the compact body goal. Data in ProgressInsights.swift.

/// "Protein meals  21 of 28" with what counts as one, and an ⓘ (outside the row's one VoiceOver
/// element, so it stays reachable).
struct ProgressProteinMealsRow: View {
    let protein: ProgressProteinMeals

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("Protein meals")
                    .font(NinaFont.row)
                    .info(BodyPageInfo.proteinMeals(minimum: Fmt.grams(protein.minimum)))
                Spacer(minLength: NinaSpace.xs)
                Text(protein.period.text)
                    .font(NinaFont.metricXS)
                    .foregroundStyle(NutrientStyle.ink(.protein))
                    .accessibilityHidden(true)
            }
            row
        }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            MeterBar(fraction: protein.period.share, fill: NutrientStyle.color(.protein))
            Text("A meal counts from \(Fmt.grams(protein.minimum)) of protein. Logged days up to yesterday.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Protein meals")
        .accessibilityValue("\(protein.period.text), counted from \(Fmt.grams(protein.minimum)) per meal")
    }
}

/// Average eaten vs. target per day type ("By day type").
struct ProgressTypeAveragesCard: View {
    let rows: [ProgressTypeAverage]

    var body: some View {
        BodyPageInfoSection(title: "By day type", symbol: "calendar.badge.clock", trailing: "eaten / target",
                            about: BodyPageInfo.byDayType) {
            VStack(spacing: NinaSpace.m) {
                ForEach(rows) { row in
                    ProgressTypeAverageRow(row: row)
                }
            }
            Text("Average per logged day of each type up to yesterday, against that type's calorie target. Paused days and days marked incomplete are left out.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "🏋️ Gym · 12 days   2,410 / 2,500 kcal" and a bar in the verdict's colour.
struct ProgressTypeAverageRow: View {
    let row: ProgressTypeAverage

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                if !row.emoji.isEmpty {
                    Text(row.emoji)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(row.name)
                        .font(NinaFont.row)
                        .lineLimit(1)
                    Text(row.days == 1 ? "1 day" : "\(row.days) days")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: NinaSpace.xs)
                MetricText(value: Fmt.energy(row.averageIntake, showUnit: false),
                           unit: "/ " + Fmt.energy(row.averageTarget), font: NinaFont.metricXS)
            }
            MeterBar(fraction: row.share, fill: tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Fmt.energy(row.averageIntake)) eaten on average, target \(Fmt.energy(row.averageTarget))")
    }

    /// "🏋️ Gym · 12 days".
    private var title: String {
        let name = row.emoji.isEmpty ? row.name : row.emoji + " " + row.name
        return "\(name) · \(row.days) \(row.days == 1 ? "day" : "days")"
    }

    /// On target (the day-adherence band), over, or under – the colours of the calories chart.
    private var tint: Color {
        if row.isInBand { return NinaChart.verdictColor(.onTrack) }
        return NinaChart.verdictColor(row.isOver ? .outside : .under)
    }
}

/// The long-term body goal, compact: one bar per row (lean mass, fat mass, body fat) and the
/// series it is measured with. The whole card opens the Body page.
struct ProgressGoalCard: View {
    let goal: BodyPageGoal
    @Environment(AppModel.self) private var app

    var body: some View {
        NinaCard("Body goal", symbol: "target", tint: NinaColor.body, value: goal.goalText, action: { app.showProgress(.body) }) {
            content
        }
        .accessibilityHint("Opens the Body page")
    }

    @ViewBuilder
    private var content: some View {
        if goal.card.isEmpty {
            Text(BodyGoalCard.emptyText)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ForEach(goal.card.rows) { row in
                ProgressGoalRow(row: row)
            }
        }
        if let measured {
            Text(measured)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
    }

    /// "Measured with: DEXA scan".
    private var measured: String? {
        guard let series = goal.seriesTitle, !goal.card.isEmpty else { return nil }
        return "Measured with: \(series)"
    }
}

/// "Lean mass   +0.6 of +2.1 kg" over a thin bar.
struct ProgressGoalRow: View {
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
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.kind.title)
        .accessibilityValue(row.text)
    }
}
