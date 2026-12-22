import SwiftUI
import BinisoftKit
import NinaCore

// NinaAppMenu – the ••• "More" menu that reaches Goals & Plan, the tour and Settings from every
// iPhone tab (round 7). On iPhone the tab bar has no Settings tab, so without it Settings, the tour
// and the goals were only one menu on Today away; iPad and Mac reach them from the sidebar, the
// menu bar and ⌘, – there it isn't added.
//
// Usage:
//     .ninaAppMenu()                       // adds ••• to the toolbar's trailing side on iPhone
//     NinaAppMenu { Button("Select…") {} } // a screen's own items first, then the three
//     Menu { …; NinaAppMenuItems() }       // inside a screen's existing ••• menu (Today's)
//
// Plan and Search use it (round 7); Today keeps its own ••• with these three items at its end,
// Foods and Progress can add `.ninaAppMenu()` to their toolbars.

/// Goals & Plan, the tour (not in the sandbox) and Settings – the items every ••• menu ends with.
struct NinaAppMenuItems: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button("Goals & Plan", systemImage: "target") { app.sheet = .goals }
        if !app.isSandbox {
            Button("\(AppInfo.name) Tour", systemImage: "graduationcap") { app.startTour() }
        }
        Button("Settings", systemImage: "gear") { app.sheet = .settings }
    }
}

/// ••• with a screen's own items (if any), a divider, then `NinaAppMenuItems`.
struct NinaAppMenu<Items: View>: View {
    let items: Items
    let hasItems: Bool

    init(@ViewBuilder items: () -> Items) {
        self.items = items()
        hasItems = true
    }

    var body: some View {
        Menu {
            if hasItems {
                items
                Divider()
            }
            NinaAppMenuItems()
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .accessibilityLabel("More")
    }
}

extension NinaAppMenu where Items == EmptyView {
    init() {
        items = EmptyView()
        hasItems = false
    }
}

extension View {
    /// iPhone (a compact width): ••• with Goals & Plan, the tour and Settings on the toolbar's
    /// trailing side. iPad in a regular width and the Mac: nothing (the sidebar and the menus
    /// have them).
    func ninaAppMenu() -> some View {
        modifier(NinaAppMenuToolbar())
    }
}

private struct NinaAppMenuToolbar: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbar {
            if sizeClass == .compact {
                ToolbarItem(placement: .topBarTrailing) {
                    NinaAppMenu()
                }
            }
        }
        #else
        content
        #endif
    }
}
