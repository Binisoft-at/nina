import SwiftUI
import NinaCore

// The Coach page, the coach on the wrist (round 6, round 7): today's checks as round tiles
// (Streaks-like – a tap ticks a check with a success haptic and Undo; the weigh-in and the weekly
// tape open the Digital Crown), how many are done, the open morning weigh-in as a wide button on
// top, then the pace: the status in words, the 7-day average and the rate, the plan's corridor as
// a gauge, and what only the iPhone knows from Apple Health. At the bottom: when iCloud last synced.

/// The Coach page (third, under Today and Log): the weigh-in, the tiles and the pace.
struct WatchCoachPage: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.isLuminanceReduced) private var isDimmed

    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.m) {
                if let coach = model.coach {
                    content(coach)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
                WatchSyncLine()
            }
            .padding(.horizontal, NinaSpace.xs)
            .padding(.bottom, NinaSpace.xl)
        }
        .navigationTitle("Coach")
        .containerBackground(WatchStyle.page(isDimmed), for: .tabView)
    }

    @ViewBuilder
    private func content(_ coach: WatchCoachData) -> some View {
        if WatchCoach.weighInOpen(coach.tiles) {
            WatchWeighInHero(latest: coach.latestWeight) { model.route = .weighIn }
        }
        if !coach.tiles.isEmpty {
            WatchChecksHeader(tiles: coach.tiles)
            WatchCheckTiles(coach: coach)
        }
        if !coach.tiles.contains(where: { $0.action == .weighIn }) {
            WatchWeighInRow(latest: coach.latestWeight) { model.route = .weighIn }
        }
        if coach.status != nil || coach.healthMorning != nil {
            WatchPaceCard(coach: coach)
        }
    }
}

/// "◔ 2 of 4 done" over the tiles – "✓ All done today" once every tile is done (or not today),
/// which scales in with the last tick.
private struct WatchChecksHeader: View {
    let tiles: [CoachBoard.StripItem]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isDimmed

    private var allDone: Bool { WatchCoach.allDone(tiles) }

    var body: some View {
        ZStack {
            if allDone {
                WatchAllDoneLabel(isDimmed: isDimmed)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale.combined(with: .opacity))
            } else {
                progress
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(NinaMotion.pick(NinaMotion.settle, reduceMotion: reduceMotion), value: allDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(allDone ? "All done today" : WatchCoach.progressText(tiles, spoken: true))
        .accessibilityAddTraits(.isHeader)
    }

    /// A 28 pt ring with the number handled in it (drawn here rather than an accessory gauge,
    /// whose own size differs from watch to watch), then "of 4 done".
    private var progress: some View {
        let counts = WatchCoach.progress(tiles)
        let fraction = counts.total > 0 ? Double(counts.handled) / Double(counts.total) : 0
        return HStack(spacing: NinaSpace.xs) {
            ZStack {
                Circle()
                    .stroke(ForestStyle.track, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: min(max(fraction, 0), 1))
                    .stroke(ForestStyle.brand, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(counts.handled)")
                    .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(ForestStyle.primary)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: 28, height: 28)
            Text("of \(counts.total) done")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ForestStyle.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

/// "✓ All done today": every tile is done (or not today). Dimmed: an outline instead of the fill.
private struct WatchAllDoneLabel: View {
    let isDimmed: Bool

    var body: some View {
        if isDimmed {
            Label("All done today", systemImage: "checkmark.circle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ForestStyle.secondary)
                .padding(.horizontal, NinaSpace.m)
                .padding(.vertical, NinaSpace.xs + 2)
                .overlay { Capsule().strokeBorder(ForestStyle.secondary, lineWidth: 1) }
        } else {
            Label("All done today", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(NinaColor.forestDeep)
                .padding(.horizontal, NinaSpace.m)
                .padding(.vertical, NinaSpace.xs + 2)
                .background(ForestStyle.brand, in: Capsule())
        }
    }
}

/// The morning weigh-in while it is open: a wide button on top of the page ("⚖︎ Weigh in / Last
/// 74.2 kg").
private struct WatchWeighInHero: View {
    let latest: Double?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: NinaSpace.s) {
                Image(systemName: "scalemass.fill")
                    .font(.title3)
                    .foregroundStyle(NinaColor.body)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Weigh in")
                        .font(.headline)
                        .foregroundStyle(ForestStyle.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let latest {
                        Text("Last \(Fmt.kilograms(latest))")
                            .font(.caption2)
                            .foregroundStyle(ForestStyle.secondary)
                            .privacySensitive()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, NinaSpace.m)
            .padding(.vertical, NinaSpace.s)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: NinaRadius.card, style: .continuous)
                    .strokeBorder(NinaColor.body, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the weigh-in with the Digital Crown")
    }
}

/// The checks as a grid of round tiles in the Today strip's order: three columns, two at the
/// accessibility text sizes. The open weigh-in has its own button on top. The double tap ticks
/// (or opens) the next open tile while the Coach page is on screen.
private struct WatchCheckTiles: View {
    let coach: WatchCoachData

    @Environment(WatchModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : 3
        // Top-aligned: a tile whose title takes two lines doesn't push its neighbour's circle down.
        return Array(repeating: GridItem(.flexible(), spacing: NinaSpace.xs, alignment: .top), count: count)
    }

    var body: some View {
        let tiles = WatchCoach.gridTiles(coach.tiles)
        let next = WatchCoach.nextOpen(tiles)?.id
        LazyVGrid(columns: columns, spacing: NinaSpace.s) {
            ForEach(tiles) { (item: CoachBoard.StripItem) in
                WatchCheckTile(item: item, title: WatchCoach.pillTitle(item, plan: coach.plan),
                               doubleTap: item.id == next && model.page == .coach && model.route == nil) {
                    tap(item)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func tap(_ item: CoachBoard.StripItem) {
        switch WatchCoach.act(for: item) {
        case .weighIn?:
            model.route = .weighIn
        case .measure(let sites)?:
            model.openMeasure(sites)
        case .check(let id)?:
            model.toggleCheck(id, on: coach.day)
        case nil:
            break
        }
    }
}

/// One tile: a 44 pt circle with the emoji or symbol, the title under it (it stays when done, so
/// two done checks can be told apart). Open: outlined (body colour for the weigh-in and tape);
/// done: lime with a ✓ badge (an outline while dimmed); not today: dimmed with a – badge.
private struct WatchCheckTile: View {
    let item: CoachBoard.StripItem
    let title: String
    let doubleTap: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isDimmed
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isBody: Bool { item.kind != .check }
    private var tint: Color { isBody ? NinaColor.body : ForestStyle.brand }
    private var isCheck: Bool { item.kind == .check }

    var body: some View {
        Button(action: action) {
            VStack(spacing: NinaSpace.xxs + 1) {
                circle
                titleText
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .handGestureShortcut(.primaryAction, isEnabled: doubleTap)
        .animation(NinaMotion.pick(NinaMotion.settle, reduceMotion: reduceMotion), value: item.state)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(accessibilityState)
        .accessibilityAddTraits(isCheck ? .isToggle : [])
    }

    private var accessibilityText: String {
        [title, item.state == .open ? item.detail : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private var accessibilityState: String {
        switch item.state {
        case .done: return "Done"
        case .skipped: return "Not today"
        case .open: return isCheck ? "Open" : ""
        }
    }

    /// Filled when done, unless the screen is dimmed (then an outline: little light).
    private var isFilled: Bool { item.state == .done && !isDimmed }

    private var circle: some View {
        ZStack {
            Circle()
                .fill(isFilled ? tint : (isDimmed ? Color.clear : WatchStyle.fill))
            if item.state == .open || (item.state == .done && isDimmed) {
                Circle()
                    .strokeBorder(item.state == .done ? tint : tint.opacity(isDimmed ? 0.6 : 1), lineWidth: 2)
            }
            icon
                .font(.title3.weight(.semibold))
                .opacity(item.state == .skipped ? 0.5 : 1)
        }
        .frame(width: 44, height: 44)
        .overlay(alignment: .bottomTrailing) {
            badge
        }
    }

    @ViewBuilder
    private var icon: some View {
        if !item.emoji.isEmpty {
            Text(item.emoji)
        } else {
            Image(systemName: item.symbol.isEmpty ? "circle" : item.symbol)
                .foregroundStyle(isFilled ? NinaColor.forestDeep : tint)
        }
    }

    /// ✓ when done, – when not today.
    @ViewBuilder
    private var badge: some View {
        switch item.state {
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(ForestStyle.brand)
                .frame(width: 18, height: 18)
                .background(NinaColor.forestDeep, in: Circle())
                .overlay { Circle().strokeBorder(ForestStyle.brand, lineWidth: 1.5) }
                .offset(x: 3, y: 3)
                .transition(.scale.combined(with: .opacity))
        case .skipped:
            Image(systemName: "minus")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(ForestStyle.primary)
                .frame(width: 18, height: 18)
                .background(NinaColor.tileApp, in: Circle())
                .offset(x: 3, y: 3)
        case .open:
            EmptyView()
        }
    }

    private var titleText: some View {
        VStack(spacing: 0) {
            // One line whole; else one line a little smaller when that's all it takes ("Vitamin D",
            // never "Vitamin" / "D"); else up to two lines at the size ("Narrow / waist").
            ViewThatFits(in: .horizontal) {
                titleLine
                    .lineLimit(1)
                WatchSlightlySmaller(scale: WatchSlightlySmaller.least) {
                    titleLine
                        .lineLimit(1)
                        .minimumScaleFactor(WatchSlightlySmaller.least)
                }
                titleLine
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = item.detail, item.state == .open {
                // "overdue 3 days"
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NinaColor.outside)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    /// The title at its size and colour, centred.
    private var titleLine: some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(item.state == .skipped ? ForestStyle.secondary : ForestStyle.primary)
            .multilineTextAlignment(.center)
    }
}

/// A text that may shrink to `scale` to fit on one line: to the `ViewThatFits` around it, its
/// ideal width is the shrunk one, so that look is picked only when the shrinking is enough – a
/// longer title moves on to two lines at the full size instead of being cut.
private struct WatchSlightlySmaller: Layout {
    /// No smaller than this ("Vitamin D" in a narrow column).
    static let least: CGFloat = 0.85

    var scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        if let width = proposal.width, width.isFinite {
            return text.sizeThatFits(proposal)
        }
        let ideal = text.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height))
        return CGSize(width: (ideal.width * scale).rounded(.up), height: ideal.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// "⚖︎ Weigh In / Last 74.2 kg": the weigh-in when it isn't a tile (done this morning, or seen in
/// Apple Health on the iPhone) – a second one still counts, the weight signal decides.
private struct WatchWeighInRow: View {
    let latest: Double?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: NinaSpace.s) {
                Image(systemName: "scalemass.fill")
                    .foregroundStyle(NinaColor.body)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Weigh In")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ForestStyle.primary)
                    if let latest {
                        Text("Last \(Fmt.kilograms(latest))")
                            .font(.caption2)
                            .foregroundStyle(ForestStyle.secondary)
                            .privacySensitive()
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(ForestStyle.secondary)
            }
            .padding(.horizontal, NinaSpace.m - 2)
            .padding(.vertical, NinaSpace.s)
            .frame(minHeight: 44)
            .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the weigh-in with the Digital Crown")
    }
}

/// The pace: "Slower than planned" after its symbol (the tortoise, in its colour; the words
/// white), "avg 67.1 · +0.11/wk", the plan's corridor with your rate as a dot, this morning's
/// Apple Health weigh-in from the iPhone, and – under the watch's own numbers – where Health
/// weigh-ins count.
private struct WatchPaceCard: View {
    let coach: WatchCoachData

    @Environment(\.isLuminanceReduced) private var isDimmed

    private var tone: NinaTone {
        switch coach.status?.tone ?? .neutral {
        case .good: .onTrack
        case .watch: .outside
        case .alert: .alert
        case .neutral: .neutral
        }
    }

    /// VoiceOver: where the numbers come from.
    private var sourceHint: String {
        coach.statusIsFromPhone ? "Worked out on your iPhone" : ""
    }

    /// The state's symbol, the same as on the iPhone and the widgets (NinaCore `PaceSymbol`):
    /// slower than planned is the tortoise, faster the hare.
    private var toneSymbol: String {
        PaceSymbol(word: coach.status?.word)?.symbol ?? tone.symbol
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            if let status = coach.status {
                statusLine(status)
                numbers(status)
                if let pace = coach.pace, status.average != nil {
                    PaceGauge(rate: status.rate, corridor: pace.corridor, planned: pace.planned, tone: tone, style: .compact,
                              surface: NinaColor.forestDeep)
                        .padding(.vertical, NinaSpace.xxs)
                }
            }
            if let morning = coach.healthMorning {
                WatchHealthMorningLine(morning: morning)
            }
            if coach.showsHealthHint, coach.status != nil {
                Text("Weigh-ins from Apple Health count on your iPhone")
                    .font(.caption2)
                    .foregroundStyle(ForestStyle.secondary)
                    .lineLimit(3)
            }
        }
        .padding(NinaSpace.m - 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isDimmed ? Color.clear : WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        // Weight numbers and how they go: hidden while the wrist is down and on a locked watch.
        .privacySensitive()
        .accessibilityElement(children: .combine)
        .accessibilityHint(sourceHint)
    }

    @ViewBuilder
    private func statusLine(_ status: WatchCoach.Status) -> some View {
        if let word = status.word {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Image(systemName: toneSymbol)
                    .foregroundStyle(ForestStyle.symbol(tone))
                Text(word)
                    .foregroundStyle(ForestStyle.primary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            .font(.footnote.weight(.semibold))
        }
    }

    /// "avg 74.6 · +0.15/wk" (spoken: "7-day average 74.6 kilograms, gaining 0.15 kilograms a week").
    @ViewBuilder
    private func numbers(_ status: WatchCoach.Status) -> some View {
        let text = status.numbersText(number: WatchNumber.fixed)
        if !text.isEmpty {
            Text(text)
                .font(.system(.footnote, design: .rounded, weight: .medium).monospacedDigit())
                .foregroundStyle(ForestStyle.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityLabel(WatchPaceCard.spoken(status))
        }
    }

    static func spoken(_ status: WatchCoach.Status) -> String {
        var parts: [String] = []
        if let average = status.average {
            parts.append("7-day average \(WatchNumber.fixed(average, 1)) kilograms")
        }
        if let rate = status.rate {
            let amount = "\(WatchNumber.fixed(abs(rate), 2)) kilograms a week"
            if abs(rate) < 0.005 {
                parts.append("steady")
            } else {
                parts.append(rate > 0 ? "gaining \(amount)" : "losing \(amount)")
            }
        }
        return parts.joined(separator: ", ")
    }
}

/// "♥ This morning 74.6 kg": the morning weigh-in the iPhone read from Apple Health (shown only,
/// never saved on the watch).
private struct WatchHealthMorningLine: View {
    let morning: WatchSnapshotRelay.Morning

    var body: some View {
        HStack(spacing: NinaSpace.xs) {
            Image(systemName: "heart.fill")
                .foregroundStyle(Color.pink)
                .imageScale(.small)
            Text(WatchCoach.morningText(morning.kilograms, number: WatchNumber.fixed))
                .foregroundStyle(ForestStyle.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.caption2)
        .privacySensitive()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This morning's weigh-in from Apple Health, \(WatchNumber.fixed(morning.kilograms, 1)) kilograms")
    }
}
