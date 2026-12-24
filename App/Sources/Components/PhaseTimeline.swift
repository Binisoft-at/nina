import SwiftUI

// PhaseTimeline (round 6, §5.15): the plan's phases as one bar – done = neutral, running = the
// body tint with its progress filled, planned = a dashed outline – with a "you are here" marker
// and, under it, one line per phase (name, dates, state). Used on Body, My Plan and the phase review.
//
//     PhaseTimeline(phases: [
//         .init(id: "a", title: "Cut", detail: "Mar 2 – May 10", start: 0, end: 0.3, stage: .done),
//         .init(id: "b", title: "Lean gain", detail: "May 11 – ~Sep 20", start: 0.3, end: 0.75, stage: .running(0.4)),
//         .init(id: "c", title: "Maintain", detail: "from ~Sep 21", start: 0.75, end: 1, stage: .planned),
//     ], today: 0.48, onTap: { id in app.present(.phase(id)) })

struct PhaseTimeline: View {
    enum Stage: Equatable, Sendable {
        case done
        /// Running, with how much of it has passed (0…1).
        case running(Double)
        case planned
    }

    struct Phase: Identifiable {
        let id: String
        let title: String
        /// "May 11 – ~Sep 20"
        let detail: String?
        /// Where it starts and ends along the bar (0…1).
        let start: Double
        let end: Double
        let stage: Stage

        init(id: String, title: String, detail: String? = nil, start: Double, end: Double, stage: Stage) {
            self.id = id
            self.title = title
            self.detail = detail
            self.start = start
            self.end = end
            self.stage = stage
        }
    }

    let phases: [Phase]
    let today: Double?
    let showsList: Bool
    let onTap: ((String) -> Void)?

    /// The bar's height; the timeline is 10 pt taller (5 above and below: the today tick, taps).
    static let barHeight: CGFloat = 16
    /// The phase you're in: "Current" with this symbol (My Plan's pill too) – not the body
    /// tone's standing figure, which next to "Running" read as the sport.
    static let currentSymbol = "play.circle.fill"

    init(phases: [Phase], today: Double? = nil, showsList: Bool = true, onTap: ((String) -> Void)? = nil) {
        self.phases = phases
        self.today = today
        self.showsList = showsList
        self.onTap = onTap
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            barView
            if showsList {
                VStack(alignment: .leading, spacing: NinaSpace.s) {
                    ForEach(phases) { (phase: Phase) in
                        PhaseTimelineLine(phase: phase, onTap: onTap)
                    }
                }
            }
        }
    }

    /// One spoken summary of the bar; with `onTap` each segment is a button of its own instead.
    @ViewBuilder
    private var barView: some View {
        let geometry = GeometryReader { (proxy: GeometryProxy) in
            bar(width: proxy.size.width)
        }
        .frame(height: PhaseTimeline.barHeight + 10)
        if onTap != nil {
            geometry
                .accessibilityElement(children: .contain)
        } else {
            geometry
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenText)
        }
    }

    private func bar(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(phases) { (phase: Phase) in
                segment(phase, width: width)
            }
            if let today {
                marker(at: CGFloat(clamp(today)) * width)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: width, height: PhaseTimeline.barHeight + 10, alignment: .topLeading)
    }

    /// A segment; with `onTap` a button that opens its phase, as tall as the whole bar (26 pt).
    @ViewBuilder
    private func segment(_ phase: Phase, width: CGFloat) -> some View {
        let x = CGFloat(clamp(phase.start)) * width + 1
        let shape = PhaseTimelineSegment(phase: phase, height: PhaseTimeline.barHeight)
            .frame(width: segmentWidth(phase, width), height: PhaseTimeline.barHeight)
        if let onTap {
            Button {
                onTap(phase.id)
            } label: {
                shape
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(phase.title), \(PhaseTimelineLine.stageText(phase.stage))")
            .accessibilityHint("Opens the phase")
            .offset(x: x)
        } else {
            shape
                .offset(x: x, y: 5)
        }
    }

    private func segmentWidth(_ phase: Phase, _ width: CGFloat) -> CGFloat {
        let span = CGFloat(clamp(phase.end) - clamp(phase.start)) * width - 2
        return max(6, span)
    }

    /// "You are here": a 3 pt line across the bar.
    private func marker(at x: CGFloat) -> some View {
        Capsule()
            .fill(Color.primary)
            .overlay { Capsule().strokeBorder(NinaColor.card, lineWidth: 1) }
            .frame(width: 4, height: PhaseTimeline.barHeight + 10)
            .offset(x: x - 2)
    }

    private func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    private var spokenText: String {
        var parts = phases.map { (phase: Phase) -> String in
            "\(phase.title), \(PhaseTimelineLine.stageText(phase.stage))"
        }
        if today != nil { parts.append("Today is marked") }
        return "Phases: " + parts.joined(separator: "; ")
    }
}

/// One phase on the bar.
private struct PhaseTimelineSegment: View {
    let phase: PhaseTimeline.Phase
    let height: CGFloat

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
    }

    var body: some View {
        switch phase.stage {
        case .done:
            shape.fill(Color.secondary.opacity(0.3))
        case .running(let progress):
            GeometryReader { (proxy: GeometryProxy) in
                ZStack(alignment: .leading) {
                    shape.fill(NinaColor.body.opacity(0.25))
                    shape.fill(NinaColor.body)
                        .frame(width: max(height, proxy.size.width * CGFloat(min(max(progress, 0), 1))))
                }
            }
        case .planned:
            shape.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }
}

/// One line under the bar: a swatch in the segment's style, the name, the dates, the state.
private struct PhaseTimelineLine: View {
    let phase: PhaseTimeline.Phase
    let onTap: ((String) -> Void)?

    static func stageText(_ stage: PhaseTimeline.Stage) -> String {
        switch stage {
        case .done: "Done"
        case .running: "Current"
        case .planned: "Planned"
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var tone: NinaTone {
        if case .running = phase.stage { return .body }
        return .neutral
    }

    /// Done ✓, Current and Planned 📅 as in My Plan's phase list (the neutral tone's own symbol
    /// is the hourglass of "still learning", the body tone's a standing figure).
    private var symbol: String? {
        switch phase.stage {
        case .done: "checkmark"
        case .running: PhaseTimeline.currentSymbol
        case .planned: "calendar"
        }
    }

    var body: some View {
        if let onTap {
            Button {
                onTap(phase.id)
            } label: {
                line
            }
            .buttonStyle(.plain)
        } else {
            line
        }
    }

    /// The pill sits next to the name; at the accessibility sizes under it ("Current" would break).
    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            PhaseTimelineSegment(phase: phase, height: 8)
                .frame(width: 18, height: 8)
                .accessibilityHidden(true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    names
                    pill
                }
                Spacer(minLength: 0)
            } else {
                names
                Spacer(minLength: NinaSpace.s)
                pill
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(phase.title)
                .font(.subheadline.weight(.semibold))
            if let detail = phase.detail {
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var pill: some View {
        StatusPill(tone: tone, text: PhaseTimelineLine.stageText(phase.stage), symbol: symbol)
    }
}
