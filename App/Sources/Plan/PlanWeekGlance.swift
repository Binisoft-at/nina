import SwiftUI
import BinisoftKit
import NinaCore

/// The Plan tab's week at a glance (round 7), above "Next 7 days": one column per day – the
/// weekday letter, the day type as a tile (filled: picked by hand, outlined: from the schedule,
/// dashed: suggested) and a bar of what's planned against the day's goal (today: eaten solid,
/// planned light). A tap opens the day on Today. Without day types only the bars show; without
/// goals the bars compare the days with each other. At the largest text sizes the bars give way
/// and the days wrap onto two rows. Built on NinaCore's `WeekSummary`.
struct PlanWeekGlance: View {
    let summary: WeekSummary
    let open: (DayKey) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            // Four and three: room for the letters and tiles at the largest sizes; no bars.
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                row(Array(summary.days.prefix(4)), bars: false)
                row(Array(summary.days.dropFirst(4)), bars: false)
            }
        } else {
            row(summary.days, bars: true)
        }
    }

    private func row(_ days: [WeekSummary.Day], bars: Bool) -> some View {
        HStack(alignment: .bottom, spacing: NinaSpace.xs) {
            ForEach(days) { (day: WeekSummary.Day) in
                Button {
                    open(day.day)
                } label: {
                    PlanWeekColumn(day: day, today: summary.today, scale: summary.scale,
                                   showsType: summary.hasDayTypes, showsBar: bars)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken(day))
                .accessibilityHint("Opens this day on Today")
            }
        }
        .padding(.vertical, NinaSpace.xs)
    }

    /// "Saturday, gym day, 1,200 of 2,450 kcal planned"; today: "Today, rest day, 1,450 of 2,100
    /// kcal eaten, 600 kcal planned".
    private func spoken(_ day: WeekSummary.Day) -> String {
        let today = summary.today
        let name = today.days(to: day.day) <= 1
            ? Fmt.dayTitle(day.day, today: today)
            : day.day.date().formatted(.dateTime.weekday(.wide))
        var parts = [name]
        if let type = day.dayType {
            let source = type.source == .manual ? ", picked by hand" : (type.source == .suggested ? ", suggested" : "")
            parts.append("\(type.name.lowercased()) day\(source)")
        }
        let goal = day.hasGoal ? " of \(Fmt.energy(day.goal))" : ""
        switch day.tense(today: today) {
        case .past, .today:
            if day.hasEaten || day.tense(today: today) == .today {
                parts.append("\(Fmt.energy(day.eaten, showUnit: false))\(goal.isEmpty ? " kcal" : goal) eaten")
            }
            if day.hasPlanned { parts.append("\(Fmt.energy(day.planned)) planned") }
        case .ahead:
            if day.hasPlanned {
                parts.append("\(Fmt.energy(day.planned, showUnit: false))\(goal.isEmpty ? " kcal" : goal) planned")
            } else {
                parts.append(day.hasGoal ? "nothing planned, goal \(Fmt.energy(day.goal))" : "nothing planned")
            }
        }
        return parts.joined(separator: ", ")
    }
}

/// One day of the glance: letter, type tile, bar.
private struct PlanWeekColumn: View {
    let day: WeekSummary.Day
    let today: DayKey
    /// The week's largest goal or total: the bars' shared height when a day has no goal.
    let scale: Double
    let showsType: Bool
    let showsBar: Bool

    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 64

    private var isToday: Bool { day.day == today }

    var body: some View {
        VStack(spacing: NinaSpace.xs + 2) {
            if showsBar {
                PlanWeekBar(day: day, today: today, scale: scale)
                    .frame(width: 12, height: barHeight)
            }
            if showsType {
                typeTile
            }
            Text(Fmt.weekdayLetter(day.day))
                .font(NinaFont.micro.weight(isToday ? .bold : .semibold))
                .foregroundStyle(isToday ? NinaColor.accentInk : Color.secondary)
                .padding(.horizontal, NinaSpace.xs + 2)
                .padding(.vertical, NinaSpace.xxs)
                .background {
                    if isToday { Capsule().fill(NinaColor.accent.opacity(0.14)) }
                }
        }
        .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var typeTile: some View {
        if let type = day.dayType {
            Text(type.mark)
                .font(type.emoji.isEmpty ? NinaFont.micro.weight(.bold) : Font.system(size: tile * 0.5))
                .foregroundStyle(type.source == .manual ? Color.white : NinaColor.accentInk)
                .frame(width: tile, height: tile)
                .background { tileBackground(type.source) }
        } else {
            // No type on this day (a plan without a default type): keep the columns level.
            Color.clear
                .frame(width: tile, height: tile)
        }
    }

    /// Filled when picked by hand, outlined from the schedule, dashed when only suggested – the
    /// Plan day button's looks.
    @ViewBuilder
    private func tileBackground(_ source: WeekSummary.Source) -> some View {
        let shape = RoundedRectangle(cornerRadius: NinaRadius.badge(tile), style: .continuous)
        switch source {
        case .manual:
            shape.fill(NinaColor.actionFill)
        case .schedule:
            shape.fill(NinaColor.accent.opacity(0.12))
                .overlay { shape.strokeBorder(NinaColor.accent.opacity(0.6), lineWidth: 1) }
        case .suggested:
            shape.strokeBorder(NinaColor.accent.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        }
    }
}

/// A vertical bar: the goal is its full height; eaten (solid accent) from the bottom, planned
/// (light) above it; a day past its goal gets an orange cap.
private struct PlanWeekBar: View {
    let day: WeekSummary.Day
    let today: DayKey
    let scale: Double

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let parts = fractions
            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(Color.secondary.opacity(0.14))
                VStack(spacing: 0) {
                    if isOver {
                        Rectangle()
                            .fill(NinaColor.outside)
                            .frame(height: 3)
                    }
                    Rectangle()
                        .fill(NinaColor.planned)
                        .frame(height: max(0, height * parts.planned - (isOver ? 3 : 0)))
                    Rectangle()
                        .fill(NinaColor.accent)
                        .frame(height: height * parts.eaten)
                }
                .clipShape(Capsule())
            }
        }
        .accessibilityHidden(true)
    }

    /// The day's goal as the full bar, else the week's scale.
    private var fractions: (eaten: Double, planned: Double) {
        if day.hasGoal { return day.fractions(today: today) }
        guard scale > 0 else { return (0, 0) }
        let goalless = WeekSummary.Day(day: day.day, eaten: day.eaten, planned: day.planned, goal: scale,
                                       eatenCount: day.eatenCount, plannedCount: day.plannedCount)
        return goalless.fractions(today: today)
    }

    /// Past the goal plus its band: eaten on a day gone, everything on today or ahead.
    private var isOver: Bool {
        guard day.hasGoal else { return false }
        return day.tense(today: today) == .past ? day.isOver : day.isPlannedOver
    }
}
