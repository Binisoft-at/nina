import SwiftUI
import BinisoftKit
import NinaCore

// Settings rows (round 6, §4.7): an icon tile in one of the four category hues – food (accent),
// water, body (indigo) and app (grey) –, the title in the primary colour, an optional second line
// (with a status dot) and a trailing value. NavigationLinks add their own chevron; rows that open
// a sheet show one themselves, rows that open a menu show ⌃⌄. At the accessibility sizes the value
// moves under the title instead of squeezing it.

struct SettingsTileRow: View {
    enum Trailing {
        case none, chevron, menu
    }

    let title: String
    let symbol: String
    let hue: NinaTileHue
    let value: String?
    let detail: String?
    /// A dot in this tone before the detail line (the iCloud status).
    let status: NinaTone?
    let trailing: Trailing

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, symbol: String, hue: NinaTileHue, value: String? = nil, detail: String? = nil,
         status: NinaTone? = nil, trailing: Trailing = .none) {
        self.title = title
        self.symbol = symbol
        self.hue = hue
        self.value = value
        self.detail = detail
        self.status = status
        self.trailing = trailing
    }

    /// The tile: 30 pt like iOS Settings, 22 pt in the Mac's denser forms.
    static var tileSize: CGFloat {
        #if os(macOS)
        return 22
        #else
        return 30
        #endif
    }

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            NinaIconTile(symbol, hue: hue, size: Self.tileSize)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titles
                    valueText
                }
                Spacer(minLength: 0)
            } else {
                titles
                Spacer(minLength: NinaSpace.s)
                valueText
            }
            trailingMark
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(title)
                .font(NinaFont.row)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                detailLine(detail)
            }
        }
    }

    private func detailLine(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let status {
                Circle()
                    .fill(status.fill)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
        }
    }

    @ViewBuilder
    private var valueText: some View {
        if let value {
            Text(value)
                .font(NinaFont.row)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailingMark: some View {
        switch trailing {
        case .none:
            EmptyView()
        case .chevron:
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        case .menu:
            Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// A settings row that is a button: the Form's own row highlight on iPhone and iPad; plain on
    /// the Mac, where a Form button would put a push-button bezel around the whole row.
    @ViewBuilder
    func settingsRowButton() -> some View {
        #if os(macOS)
        self.buttonStyle(.plain)
        #else
        self
        #endif
    }
}

/// The words of the Settings summary row and the iCloud row.
@MainActor
enum SettingsSummary {
    /// "Lean gain · 2,400 kcal · Gym day": the running phase, today's calorie goal and today's day
    /// type – whatever of it there is (without a plan: just the goal).
    static func goals(_ app: AppModel) -> String {
        let today = app.today
        let settings = app.settings
        var parts: [String] = []
        if let phase = settings.plan.activePhase(on: today) {
            let name = phase.name.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { parts.append(name) }
        }
        parts.append(Fmt.energy(settings.targets(for: today).energy))
        if let chip = settings.todayCoachChip(for: today, today: today) {
            parts.append(chip.title)
        }
        return parts.joined(separator: " · ")
    }

    /// The iCloud row's dot: on track while sync is healthy, the warm "outside" tone otherwise.
    static func syncTone(_ monitor: SyncMonitor) -> NinaTone {
        monitor.state.isHealthy ? .onTrack : .outside
    }
}

/// Settings → iCloud (iPhone, iPad, the Mac's sheet): the kit's sync status with the account and
/// the last error, and Where Your Data Lives.
struct SettingsICloudPage: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Form {
            SyncStatusSection(monitor: app.sync, footer: SettingsView.syncFooter) {
                // The kit's page, on Nina's surfaces through BinisoftSurfaces (NinaApp.init).
                DataLocationView(sections: SettingsView.dataSections, monitor: app.sync)
            }
            // The kit's section: its rows on Nina's card colour too.
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("iCloud & Data")
    }
}

/// Settings → Data (iPhone, iPad, the Mac's sheet): iCloud with its status, Import & Export, Back
/// Up Everything (Import & Export opens and starts it), Recently Deleted and Hidden Foods. The Mac's
/// Settings window has its own Data tab (SettingsMacTabs.swift).
struct SettingsDataSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let monitor = app.sync
        Section {
            NavigationLink {
                SettingsICloudPage()
            } label: {
                SettingsTileRow("iCloud", symbol: "icloud.fill", hue: .app, detail: monitor.summary,
                                status: SettingsSummary.syncTone(monitor))
            }
            Button {
                app.present(.importData(nil))
            } label: {
                SettingsTileRow("Import & Export", symbol: "square.and.arrow.up.on.square.fill", hue: .app, trailing: .chevron)
            }
            .settingsRowButton()
            Button {
                // Import & Export opens and starts Back Up Everything (the folder picker follows).
                ImportBackupRequest.request()
                app.present(.importData(nil))
            } label: {
                SettingsTileRow("Back Up Everything", symbol: "externaldrive.fill", hue: .app, trailing: .chevron)
            }
            .settingsRowButton()
            NavigationLink {
                TrashView()
            } label: {
                SettingsTileRow("Recently Deleted", symbol: "trash.fill", hue: .app)
            }
            NavigationLink {
                HiddenFoodsView()
            } label: {
                SettingsTileRow("Hidden Foods", symbol: "eye.slash.fill", hue: .app)
            }
        } header: {
            Text("Data")
        } footer: {
            Text(SettingsView.syncFooter)
        }
        .ninaRowSurface()
        .task { await monitor.refreshAccount() }
    }
}
