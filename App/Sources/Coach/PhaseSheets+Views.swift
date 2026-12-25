import SwiftUI
import NinaCore

// Round 6 pieces of the phase sheet and the phase review (§6 Phase sheets): the goal as three
// selectable cards, the dates as one row that opens the pickers, and the review's choices as
// selectable option rows whose verb becomes the sheet's primary button. Plain values in.

// MARK: - Goal

/// Gain · Maintain · Lose as three cards in a row (symbol and word), the body tint on the chosen
/// one; stacked at the accessibility sizes. VoiceOver reads each as a selectable button.
struct PhaseGoalCards: View {
    @Binding var goal: WeightGoal

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Taps only: loading the phase sets the goal too, and that plays no haptic.
    @State private var taps = 0
    /// One height for the three symbols (the circle is taller than the triangles), so the words
    /// share a line.
    @ScaledMetric(relativeTo: .title3) private var symbolHeight: CGFloat = 24

    private static let order: [WeightGoal] = [.gain, .maintain, .lose]

    var body: some View {
        let layout: AnyLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: NinaSpace.s))
            : AnyLayout(HStackLayout(spacing: NinaSpace.s))
        layout {
            ForEach(Self.order) { (option: WeightGoal) in
                card(option)
            }
        }
        .padding(.vertical, NinaSpace.xs)
        // The row's line starts at the card's edge, under the first card (it followed the
        // "Gain" word inside that card and looked indented).
        .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
        .sensoryFeedback(NinaHaptic.selection, trigger: taps)
    }

    private func card(_ option: WeightGoal) -> some View {
        let isOn = goal == option
        let shape = RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
        return Button {
            taps += 1
            NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) { goal = option }
        } label: {
            VStack(spacing: NinaSpace.xs) {
                Image(systemName: Self.symbol(option))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isOn ? NinaColor.body : Color.secondary)
                    .frame(height: symbolHeight)
                Text(Self.title(option))
                    .font(NinaFont.pill)
                    .foregroundStyle(isOn ? NinaColor.bodyInk : Color.primary)
            }
            // Room above the symbol and under the word at the large sizes, where the cards stack
            // and grow past their 64 pt.
            .padding(.vertical, NinaSpace.s)
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.horizontal, NinaSpace.s)
            .background { background(isOn, shape: shape) }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.title(option))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    @ViewBuilder
    private func background(_ isOn: Bool, shape: RoundedRectangle) -> some View {
        if isOn {
            shape.fill(Color.clear)
                .ninaTinted(NinaColor.body, in: shape)
                .overlay { shape.strokeBorder(NinaColor.body, lineWidth: 1.5) }
        } else {
            shape.fill(NinaColor.inner)
        }
    }

    static func title(_ goal: WeightGoal) -> String {
        switch goal {
        case .gain: "Gain"
        case .maintain: "Maintain"
        case .lose: "Lose"
        }
    }

    /// ▲ ● ▼
    static func symbol(_ goal: WeightGoal) -> String {
        switch goal {
        case .gain: "arrowtriangle.up.fill"
        case .maintain: "circle.fill"
        case .lose: "arrowtriangle.down.fill"
        }
    }
}

// MARK: - Dates

/// The dates as one row – "10 Nov → ~16 Feb 2031" – that opens the pickers under it.
struct PhaseDatesSummary: View {
    let text: String
    let isOpen: Bool

    var body: some View {
        // The dates beside the label, or under it when they don't fit (large text).
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                label
                Spacer(minLength: NinaSpace.s)
                dates
                    .fixedSize()
                chevron
            }
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    label
                    dates
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: NinaSpace.s)
                chevron
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(isOpen ? "Hides the date pickers" : "Shows the date pickers")
    }

    /// Never squeezed: in a list row a `Label` let the dates take its width ("Da / te / s").
    private var label: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Image(systemName: "calendar")
            Text("Dates")
        }
        .foregroundStyle(Color.primary)
        .lineLimit(1)
        .fixedSize()
    }

    private var dates: some View {
        Text(text)
            .font(NinaFont.metricXS)
            .foregroundStyle(.secondary)
    }

    private var chevron: some View {
        Image(systemName: "chevron.down")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
            .accessibilityHidden(true)
    }

    /// "10 Nov → ~16 Feb 2031", "From ~10 Nov", "Started 3 Mar → 30 Jun"; a year only where it
    /// isn't this year's.
    static func text(start: DayKey?, startApprox: Bool, end: DayKey?, endApprox: Bool, started: Bool, today: DayKey) -> String {
        let first = start.map { (started ? "Started " : "") + (startApprox ? "~" : "") + day($0, today: today) } ?? "No start yet"
        guard let end else { return start == nil ? first : (started ? first : "From " + first) }
        return first + " → " + (endApprox ? "~" : "") + day(end, today: today)
    }

    private static func day(_ day: DayKey, today: DayKey) -> String {
        let date = day.date()
        if day.year == today.year { return date.formatted(.dateTime.day().month(.abbreviated)) }
        return date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}

// MARK: - Review choices

/// What the phase review can do (one is chosen, then the primary button does it).
enum PhaseReviewOption: Hashable {
    case keep
    case hold
    /// A maintenance bridge of so many days before the next phase.
    case bridge(Int)
    case startNext
    case changeEnd
    /// A planned phase that is due: start it now, or in a week.
    case startNow
    case postpone
}

/// One choice of the phase review: a radio, the title, one sentence and (optionally) a line of
/// numbers; what it reveals once chosen (the targets before → after, the date picker) follows
/// in `expanded`.
struct PhaseReviewOptionRow<Expanded: View>: View {
    let title: String
    let detail: String
    let numbers: String?
    let isSelected: Bool
    let action: () -> Void
    let expanded: Expanded

    init(title: String, detail: String, numbers: String? = nil, isSelected: Bool, action: @escaping () -> Void,
         @ViewBuilder expanded: () -> Expanded) {
        self.title = title
        self.detail = detail
        self.numbers = numbers
        self.isSelected = isSelected
        self.action = action
        self.expanded = expanded()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Button(action: action) {
                label
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            if isSelected {
                expanded
                    .padding(.leading, 34)
            }
        }
    }

    private var label: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                .font(.title3)
                .foregroundStyle(isSelected ? NinaColor.body : Color.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(title)
                    .font(NinaFont.row.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Color.primary)
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let numbers {
                    Text(numbers)
                        .font(NinaFont.metricXS)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, NinaSpace.xxs)
        .contentShape(Rectangle())
    }
}

extension PhaseReviewOptionRow where Expanded == EmptyView {
    init(title: String, detail: String, numbers: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.init(title: title, detail: detail, numbers: numbers, isSelected: isSelected, action: action,
                  expanded: { EmptyView() })
    }
}

extension PhaseSheetTargetRow {
    /// The row of `CoachChangeTable`.
    var changeRow: CoachChangeRow {
        CoachChangeRow(id: id, title: title, before: before.energy, after: after.energy, detail: macroText)
    }
}
