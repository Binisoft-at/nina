import SwiftUI
import BinisoftKit
import NinaCore

/// The body page: Progress → Body on iPhone and iPad, the Body sidebar item on the Mac. Shown
/// inside a NavigationStack. Top to bottom: what's due today (each with its action), the phase
/// (the phases as a timeline, the pace gauge and where it leads), the weight card and chart, the
/// body goal, the tape tiles with their sparklines, body composition, the photos, the phases list,
/// the check-ins, the check adherence and the full histories. On a wide screen (iPad, Mac) the
/// cards under the weight chart sit in two columns.
struct BodyPageView: View {
    /// "Progress" under the Progress tab (the tab's own name, with the Body | Nutrition picker),
    /// "Body" as the Mac's sidebar item.
    let title: String

    @Environment(AppModel.self) private var app
    @State private var data: BodyPageData?
    @State private var latest: BodyPageLatestWeighIn?
    @State private var isWide = false
    /// The tape formula picked for sex "Prefer not to say" (device-only): the page reloads when it changes.
    @AppStorage(BodyPageKeys.navyFormula) private var navyFormula = ""

    init(title: String = "Body") {
        self.title = title
    }

    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, NinaSpace.l)
                .padding(.vertical, NinaSpace.m)
                .readableWidth(1100)
        }
        .background(Color.groupedBackground)
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                BodyPageAddMenu()
            }
        }
        .task(id: loadKey) {
            data = BodyPageData.load(app: app)
            latest = BodyPageLatestWeighIn.load(app: app)
        }
    }

    /// Reload on every data change, when the day changes, when Apple Health weigh-ins or body data
    /// arrive (read live, never stored) and when a tape formula is picked.
    private var loadKey: String {
        "\(app.dataVersion)-\(app.today.rawValue)-\(app.health.weightSamples.count)-\(app.health.bodyData.version)-\(navyFormula)"
    }

    @ViewBuilder
    private var content: some View {
        if let data {
            BodyPageLayout(data: data, latest: latest, isWide: isWide)
                .onGeometryChange(for: Bool.self) { proxy in
                    proxy.size.width >= 700
                } action: { newValue in
                    isWide = newValue
                }
        } else {
            ProgressView()
                .padding(NinaSpace.huge)
                .frame(maxWidth: .infinity)
        }
    }
}

/// The newest weigh-in (typed, or read live from Apple Health) for the weight card's header:
/// "Today 67.3 kg". Display only, never stored.
struct BodyPageLatestWeighIn: Equatable {
    let day: DayKey
    let kilograms: Double

    @MainActor
    static func load(app: AppModel) -> BodyPageLatestWeighIn? {
        let readings = app.store.weights().map(\.reading) + app.healthWeightReadings
        let plausible = readings.filter { WeightSignal.plausibleRange.contains($0.kilograms) }
        guard let newest = plausible.max(by: { $0.time < $1.time }) else { return nil }
        return BodyPageLatestWeighIn(day: newest.day, kilograms: newest.kilograms)
    }

    /// "Today 67.3 kg", "Yesterday 67.1 kg"; nil when older.
    func text(today: DayKey) -> String? {
        if day == today { return "Today \(Fmt.kilograms(kilograms))" }
        if day == today.adding(days: -1) { return "Yesterday \(Fmt.kilograms(kilograms))" }
        return nil
    }
}

/// The "+" menu: weigh-in, measurements, body fat, photos, check-in, plan.
private struct BodyPageAddMenu: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Menu {
            Button("Log Weight…", systemImage: "scalemass") { app.sheet = .weight(nil) }
            Button("Log Measurements…", systemImage: "ruler") { app.measureNow() }
            Button("Log Body Fat…", systemImage: "percent") { app.sheet = .assessment(nil) }
            Button(photosTitle, systemImage: "camera") {
                app.sheet = .photos(.session(BodyPhotoStart(poses: PhotoPose.session)))
            }
            if app.settings.plan.isSetUp {
                Button("Weekly Check-in…", systemImage: "checklist") { app.sheet = .checkIn(app.currentCheckInWeek) }
            }
            Divider()
            Button("My Plan…", systemImage: "list.bullet.clipboard") { app.sheet = .plan }
        } label: {
            Label("Add", systemImage: "plus")
        }
    }

    /// The photo session as the Photos card starts it (front, side, back).
    private var photosTitle: String {
        #if os(macOS)
        "Add Progress Photos…"
        #else
        "Take Progress Photos…"
        #endif
    }
}

/// The cards in order; two columns under the weight card when wide.
private struct BodyPageLayout: View {
    let data: BodyPageData
    let latest: BodyPageLatestWeighIn?
    let isWide: Bool

    var body: some View {
        VStack(spacing: NinaSpace.m) {
            top
            if isWide {
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    VStack(spacing: NinaSpace.m) {
                        goal
                        composition
                        checkIns
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    VStack(spacing: NinaSpace.m) {
                        tiles
                        timeline
                        history
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            } else {
                goal
                tiles
                composition
                timeline
                checkIns
                history
            }
        }
    }

    @ViewBuilder
    private var top: some View {
        if !data.isSetUp {
            BodyPageSetupCard()
        }
        if !data.due.isEmpty {
            BodyPageDueCard(items: data.due, today: data.today)
        }
        if let header = data.header {
            BodyPagePhaseCard(header: header, timeline: data.timeline)
        }
        BodyPageWeightCard(weight: data.weight, latest: latest?.text(today: data.today))
    }

    @ViewBuilder
    private var goal: some View {
        if let goal = data.goal {
            BodyPageGoalCard(goal: goal)
        } else if data.isSetUp {
            BodyPageGoalHint()
        }
    }

    private var tiles: some View {
        BodyPageTilesCard(tiles: data.tiles, since: data.phaseStart, baseline: data.baseline, gainLine: data.gainLine)
    }

    @ViewBuilder
    private var composition: some View {
        if !data.composition.isEmpty {
            BodyPageCompositionCard(composition: data.composition, today: data.today)
        }
        BodyPhotosCard()
    }

    /// The phases list; its bar only when the phase card above doesn't draw it already.
    @ViewBuilder
    private var timeline: some View {
        if let timeline = data.timeline {
            BodyPageTimelineCard(timeline: timeline, showsBar: data.header == nil)
        }
    }

    @ViewBuilder
    private var checkIns: some View {
        if data.isSetUp {
            BodyPageCheckInsCard(checkIns: data.checkIns)
        }
        if let checks = data.checks {
            BodyPageChecksCard(checks: checks)
        }
    }

    private var history: some View {
        BodyPageHistoryCard(measurementCount: data.measurementCount)
    }
}

// MARK: - Style

extension BodyPageTone {
    /// The round-6 state: in range = on track, slower / faster / off track = outside (warm, never
    /// red: nothing here is an emergency), no rate yet = neutral.
    var ninaTone: NinaTone {
        switch self {
        case .good: .onTrack
        case .watch, .alert: .outside
        case .neutral: .neutral
        }
    }
}

/// Colours of the body page, from the design tokens (`NinaTone`, `NinaColor`).
enum BodyPageStyle {
    /// A check that moves the scale started (creatine) on the weight chart.
    static let event: Color = NinaColor.body

    /// A status's colour (its fill; text on a pale tint takes `tone.ninaTone.ink`).
    static func color(_ tone: BodyPageTone) -> Color {
        tone.ninaTone.fill
    }

    /// A phase goal's colour: every phase is body work, so the body tint; maintain stays calm.
    static func color(_ goal: WeightGoal) -> Color {
        switch goal {
        case .gain, .lose: NinaColor.body
        case .maintain: NinaColor.under
        }
    }

    /// ▲ gain, ● maintain, ▼ lose.
    static func symbol(_ goal: WeightGoal) -> String {
        switch goal {
        case .gain: "arrowtriangle.up.fill"
        case .maintain: "circle.fill"
        case .lose: "arrowtriangle.down.fill"
        }
    }
}

/// A thin progress capsule (`MeterBar`): the fill on its own pale track.
struct BodyPageCapsule: View {
    let progress: Double
    var tint: Color = NinaColor.accent

    var body: some View {
        MeterBar(fraction: progress, fill: tint, height: 6)
    }
}

/// A row that pushes or opens something: an icon tile, title, detail, chevron. The tile grows with
/// the text size, so a large symbol never spills out of it.
struct BodyPageLinkRow: View {
    let title: String
    var detail: String?
    let symbol: String
    var hue: NinaTileHue = .body

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            NinaIconTile(symbol, hue: hue)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(title)
                    .font(NinaFont.row)
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: NinaSpace.s)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: NinaSpace.hitTarget)
        .contentShape(.rect)
    }
}
