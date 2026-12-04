import SwiftUI
import NinaCore

// Page 2, the coach on the wrist (round 6): today's checks as big round tiles (Streaks-like – a
// tap ticks a check with a success haptic and Undo; the weigh-in and the weekly tape open the
// Digital Crown), then the pace: the status in words, the 7-day average and the rate, the plan's
// corridor as a gauge, and what only the iPhone knows from Apple Health.

/// Page 2: the tiles, the weigh-in (always one tap away) and the pace.
struct WatchCoachPage: View {
    let coach: WatchCoachData?
    @Binding var route: WatchCoachRoute?

    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.m) {
                if let coach {
                    content(coach)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
            }
            .padding(.horizontal, NinaSpace.xs)
            .padding(.bottom, NinaSpace.xl)
        }
        .navigationTitle("Coach")
        .containerBackground(WatchStyle.background, for: .tabView)
    }

    @ViewBuilder
    private func content(_ coach: WatchCoachData) -> some View {
        if WatchCoach.allDone(coach.tiles) {
            WatchAllDoneLabel()
        }
        if !coach.tiles.isEmpty {
            WatchCheckTiles(coach: coach, route: $route)
        }
        if !coach.tiles.contains(where: { $0.action == .weighIn }) {
            WatchWeighInRow(latest: coach.latestWeight) { route = .weighIn }
        }
        if coach.status != nil || coach.healthMorning != nil {
            WatchPaceCard(coach: coach)
        }
    }
}

/// "✓ All done today": every tile is done (or not today).
private struct WatchAllDoneLabel: View {
    var body: some View {
        Label("All done today", systemImage: "checkmark.circle.fill")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(NinaColor.forestDeep)
            .padding(.horizontal, NinaSpace.m)
            .padding(.vertical, NinaSpace.xs + 2)
            .background(ForestStyle.brand, in: Capsule())
            .accessibilityAddTraits(.isHeader)
    }
}

/// The checks as a two-column grid of round tiles, in the Today strip's order.
private struct WatchCheckTiles: View {
    let coach: WatchCoachData
    @Binding var route: WatchCoachRoute?

    @Environment(WatchModel.self) private var model

    /// Top-aligned: a tile whose title takes two lines ("Narrow / waist") doesn't push its
    /// neighbour's circle down.
    private let columns = [GridItem(.flexible(), spacing: NinaSpace.s, alignment: .top),
                           GridItem(.flexible(), spacing: NinaSpace.s, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: NinaSpace.m) {
            ForEach(coach.tiles) { (item: CoachBoard.StripItem) in
                WatchCheckTile(item: item, title: WatchCoach.pillTitle(item, plan: coach.plan)) {
                    tap(item)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityTitle)
    }

    /// "Today's checks, 2 of 3 done".
    private var accessibilityTitle: String {
        let handled = coach.tiles.filter { $0.state != .open }.count
        return "Today's checks, \(handled) of \(coach.tiles.count) done"
    }

    private func tap(_ item: CoachBoard.StripItem) {
        switch WatchCoach.act(for: item) {
        case .weighIn?:
            route = .weighIn
        case .measure(let sites)?:
            route = .measure(sites)
        case .check(let id)?:
            model.toggleCheck(id, on: coach.day)
        case nil:
            break
        }
    }
}

/// One tile: a 52 pt circle with the emoji or symbol, the title under it (it stays when done, so
/// two done checks can be told apart). Open: outlined (body colour for the weigh-in and tape);
/// done: lime with a ✓ badge; not today: dimmed with a – badge.
private struct WatchCheckTile: View {
    let item: CoachBoard.StripItem
    let title: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isBody: Bool { item.kind != .check }
    private var tint: Color { isBody ? NinaColor.body : ForestStyle.brand }

    var body: some View {
        Button(action: action) {
            VStack(spacing: NinaSpace.xs) {
                circle
                titleText
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(NinaMotion.pick(NinaMotion.settle, reduceMotion: reduceMotion), value: item.state)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch item.state {
        case .done: return "\(title), done"
        case .skipped: return "\(title), not today"
        case .open: return [title, item.detail].compactMap { $0 }.joined(separator: ", ")
        }
    }

    private var circle: some View {
        ZStack {
            Circle()
                .fill(item.state == .done ? tint : WatchStyle.fill)
            if item.state == .open {
                Circle()
                    .strokeBorder(tint, lineWidth: 2)
            }
            icon
                .font(.title3.weight(.semibold))
                .opacity(item.state == .skipped ? 0.5 : 1)
        }
        .frame(width: 52, height: 52)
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
                .foregroundStyle(item.state == .done ? NinaColor.forestDeep : tint)
        }
    }

    /// ✓ when done, – when not today.
    @ViewBuilder
    private var badge: some View {
        switch item.state {
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(ForestStyle.brand)
                .frame(width: 20, height: 20)
                .background(NinaColor.forestDeep, in: Circle())
                .overlay { Circle().strokeBorder(ForestStyle.brand, lineWidth: 1.5) }
                .offset(x: 3, y: 3)
                .transition(.scale.combined(with: .opacity))
        case .skipped:
            Image(systemName: "minus")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(ForestStyle.primary)
                .frame(width: 20, height: 20)
                .background(NinaColor.tileApp, in: Circle())
                .offset(x: 3, y: 3)
        case .open:
            EmptyView()
        }
    }

    private var titleText: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(item.state == .skipped ? ForestStyle.secondary : ForestStyle.primary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
            if let detail = item.detail, item.state == .open {
                // "overdue 3 days"
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NinaColor.outside)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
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

/// The pace: "↗ Slower than planned" (the state's symbol in its colour, the words white), "avg 67.1
/// · +0.11/wk", the plan's corridor with your rate as a dot, this morning's Apple Health weigh-in
/// from the iPhone, and – under the watch's own numbers – where Health weigh-ins count.
private struct WatchPaceCard: View {
    let coach: WatchCoachData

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

    /// Below the corridor the arrow points down.
    private var toneSymbol: String {
        if tone == .outside, let rate = coach.status?.rate, let pace = coach.pace, pace.side(of: rate) < 0 {
            return "arrow.down.right"
        }
        return tone.symbol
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
        .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This morning's weigh-in from Apple Health, \(WatchNumber.fixed(morning.kilograms, 1)) kilograms")
    }
}
