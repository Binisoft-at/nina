import SwiftUI
import NinaCore

// The Week widget's faces (round 7): Monday to Sunday as seven small rings, like the app's week
// strip – eaten against each day's goal, planned food as beads ahead of the arc – with the week's
// average and the days on target (NinaCore `WidgetWeek`, the app's rules). A day opens Today on
// that day.

/// The Week widget. `isEmpty`: the app hasn't written a snapshot yet.
struct WeekFace: View {
    let snapshot: TodaySnapshot
    let family: WidgetFaceFamily
    var mode: WidgetFaceMode = .fullColor
    var surface: Color? = NinaColor.forest
    var isEmpty: Bool = false

    init(snapshot: TodaySnapshot, family: WidgetFaceFamily, mode: WidgetFaceMode = .fullColor, surface: Color? = NinaColor.forest,
         isEmpty: Bool = false) {
        self.snapshot = snapshot
        self.family = family
        self.mode = mode
        self.surface = surface
        self.isEmpty = isEmpty
    }

    private var week: WidgetWeek { WidgetWeek(snapshot: snapshot) }

    var body: some View {
        face
            .faceSurface()
    }

    @ViewBuilder
    private var face: some View {
        switch family {
        case .small:
            WeekSmallFace(week: week, mode: mode, isEmpty: isEmpty)
        default:
            WeekMediumFace(week: week, mode: mode, surface: surface, isEmpty: isEmpty)
        }
    }
}

/// The week's words for a face.
private struct WeekFaceText {
    let week: WidgetWeek
    let isEmpty: Bool

    var average: String? { week.averageEaten.map { Fmt.energy($0, showUnit: false) } }
    var averageLine: String? { week.averageLine { Fmt.energy($0, showUnit: false) } }
    var spoken: String { isEmpty ? "This week. Open Nina once to fill this in." : week.spoken { Fmt.energy($0, showUnit: false) } }

    /// Under the days: "5 of 6 days on target", or what to do while there's nothing to count.
    var footer: String {
        if isEmpty { return "Open Nina once to fill this in." }
        if !week.isKnown { return "Open Nina to fill in the week." }
        return week.targetLine ?? "Your week fills in day by day."
    }

    var toneSymbol: String? {
        switch week.averageTone {
        case .onTarget: "checkmark.circle.fill"
        case .over: "arrow.up.right"
        case .under: "arrow.down.right"
        case nil: nil
        }
    }

    func toneColor(_ mode: WidgetFaceMode) -> Color {
        guard mode.isFullColor else { return Color.primary }
        switch week.averageTone {
        case .onTarget: return ForestStyle.brand
        case .over: return NinaColor.outside
        case .under: return NinaColor.under
        case nil: return ForestStyle.secondary
        }
    }
}

/// Home Screen, medium: "This week" with the average, the seven rings, the days on target.
private struct WeekMediumFace: View {
    let week: WidgetWeek
    let mode: WidgetFaceMode
    let surface: Color?
    let isEmpty: Bool

    private var text: WeekFaceText { WeekFaceText(week: week, isEmpty: isEmpty) }
    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                Spacer(minLength: NinaSpace.xs)
                if let line = text.averageLine {
                    Text(line)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .privacySensitive()
                }
            }
            // The rings in the middle, the days on target at the bottom: no empty band under them.
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(week.days) { (day: WidgetWeek.Day) in
                    Link(destination: WidgetFace.ninaURL(.today(day: day.day))) {
                        WeekDayColumn(day: day, mode: mode, surface: surface)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            HStack(spacing: NinaSpace.xs) {
                if let symbol = text.toneSymbol {
                    Image(systemName: symbol)
                        .foregroundStyle(text.toneColor(mode))
                }
                Text(text.footer)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption.weight(.semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken)
    }
}

/// One day: the day type's emoji (full colour), the ring, the weekday's letter (today's in lime).
private struct WeekDayColumn: View {
    let day: WidgetWeek.Day
    let mode: WidgetFaceMode
    let surface: Color?

    private var isToday: Bool { day.tense == .today }

    var body: some View {
        VStack(spacing: NinaSpace.xxs) {
            // A day ahead with nothing planned: its empty ring quieter, its letter not – dimmed
            // with the ring it fell to 2.9 : 1 on forest.
            ring
                .frame(width: 30, height: 30)
                .opacity(day.tense == .ahead && day.planned == 0 ? 0.55 : 1)
            Text(day.letter)
                .font(.caption2.weight(isToday ? .bold : .medium))
                .foregroundStyle(letterColor)
                .faceAccentable(isToday)
        }
    }

    @ViewBuilder
    private var ring: some View {
        if mode.isFullColor {
            ProgressRing(progress: day.fraction, lineWidth: 4, tint: day.isOver ? NinaColor.outside : nil,
                         planned: day.plannedFraction, gapColor: surface ?? .clear)
        } else {
            ProgressRing(progress: day.fraction, lineWidth: 4, tint: Color.primary, gapColor: .clear)
                .faceAccentable()
        }
    }

    private var letterColor: Color {
        if isToday { return mode.isFullColor ? ForestStyle.brand : Color.primary }
        return mode.isFullColor ? ForestStyle.secondary : Color.secondary
    }
}

/// Home Screen, small: the average, seven bars on one scale with the goals as ticks, the days
/// on target.
private struct WeekSmallFace: View {
    let week: WidgetWeek
    let mode: WidgetFaceMode
    let isEmpty: Bool

    private var text: WeekFaceText { WeekFaceText(week: week, isEmpty: isEmpty) }
    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text("This week")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .faceAccentable()
            average
            Spacer(minLength: 0)
            WeekBars(week: week, mode: mode)
                .frame(height: 44)
            Text(text.footer)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken)
    }

    @ViewBuilder
    private var average: some View {
        if let value = text.average {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
                Text(value)
                    .font(NinaFont.hero(24))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .privacySensitive()
                Text("avg kcal")
                    .font(NinaFont.unit)
                    .foregroundStyle(secondary)
            }
        } else {
            Text("No finished day yet")
                .font(.caption)
                .foregroundStyle(secondary)
        }
    }
}

/// Seven bars, Monday to Sunday: eaten (today with the planned part lighter) on one scale, each
/// day's goal as a short tick.
private struct WeekBars: View {
    let week: WidgetWeek
    let mode: WidgetFaceMode

    var body: some View {
        let scale = max(week.scale, 1)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(week.days) { (day: WidgetWeek.Day) in
                VStack(spacing: 2) {
                    GeometryReader { proxy in
                        bar(day, scale: scale, height: proxy.size.height)
                            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                    }
                    Text(day.letter)
                        .font(.system(size: 9, weight: day.tense == .today ? .bold : .medium))
                        .foregroundStyle(letterColor(day))
                }
            }
        }
    }

    /// Today's letter in lime; the others in forest's secondary white (≥ 4.5 : 1; the system's
    /// secondary was 3.9 : 1 on forest), the system's secondary off forest.
    private func letterColor(_ day: WidgetWeek.Day) -> Color {
        guard mode.isFullColor else { return Color.secondary }
        return day.tense == .today ? ForestStyle.brand : ForestStyle.secondary
    }

    private func bar(_ day: WidgetWeek.Day, scale: Double, height: CGFloat) -> some View {
        let eaten = CGFloat(min(day.eaten / scale, 1)) * height
        let planned = day.tense == .past ? 0 : CGFloat(min(day.planned / scale, 1)) * height
        let goal = day.goal > 0 ? CGFloat(min(day.goal / scale, 1)) * height : nil
        return ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2)
                .fill(mode.isFullColor ? ForestStyle.track : Color.primary.opacity(0.15))
            VStack(spacing: 0) {
                if planned > 0 {
                    Rectangle()
                        .fill(mode.isFullColor ? NinaColor.planned : Color.primary.opacity(0.35))
                        .frame(height: min(planned, max(0, height - eaten)))
                }
                Rectangle()
                    .fill(barColor(day))
                    .frame(height: eaten)
                    .faceAccentable()
            }
            .clipShape(RoundedRectangle(cornerRadius: 2))
            if let goal {
                Rectangle()
                    .fill(Color.primary.opacity(0.7))
                    .frame(height: 1.5)
                    .offset(y: -goal)
            }
        }
    }

    private func barColor(_ day: WidgetWeek.Day) -> Color {
        guard mode.isFullColor else { return Color.primary }
        if day.isOver { return NinaColor.outside }
        return day.tense == .today ? ForestStyle.brand : NinaColor.ringStart
    }
}
