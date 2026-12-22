import SwiftUI
import BinisoftKit
import NinaCore

/// The Progress tab on iPhone and iPad (`AppTab.insights`): the title "Progress" (the tab's own
/// name) over one Body | Nutrition switch (`app.progressPage`; round 7: page tabs that grow with
/// the text on the iPhone, the segmented picker on a wide iPad), with Body first once a plan is set
/// up. Nutrition is the insights page (its period chips sit on the page). Shown inside the tab's
/// NavigationStack. When a plan appears (set up, imported, or synced from another device) the
/// page switches to Body once, also when that happened while this tab was never opened; a later
/// choice of Nutrition stays.
struct ProgressHome: View {
    @Environment(AppModel.self) private var app
    /// Whether the plan was set up the last time this page looked (device-only, never synced).
    @AppStorage("nina.progress.planSeen") private var planSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var app = app
        Group {
            switch app.progressPage {
            case .body: BodyPageView(title: ProgressHome.title)
            case .nutrition: InsightsView(title: ProgressHome.title)
            }
        }
        .ninaPageBar(selection: $app.progressPage, pages: pages, title: { (page: ProgressPage) -> String in page.title })
        .onAppear { followPlan() }
        .onChange(of: app.settings.plan.isSetUp) { _, _ in followPlan() }
    }

    /// Body once when a plan appears (false → true); nothing else changes the chosen page. Not in
    /// the tour's practice data or demo screenshots, which pick their page themselves.
    private func followPlan() {
        guard !app.isSandbox, !app.launch.isDemo else { return }
        let isSetUp: Bool = app.settings.plan.isSetUp
        guard isSetUp != planSeen else { return }
        planSeen = isSetUp
        guard isSetUp, app.progressPage != .body else { return }
        // The selection slides to Body, so the switch doesn't look like a jump.
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            app.progressPage = .body
        }
    }

    /// The tab's name as the page title: the page tabs name the page under it.
    static let title = "Progress"

    /// Body first once a plan is set up, else Nutrition first.
    private var pages: [ProgressPage] {
        app.settings.plan.isSetUp ? [.body, .nutrition] : [.nutrition, .body]
    }
}
