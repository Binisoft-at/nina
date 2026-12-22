import SwiftUI
import BinisoftKit
import NinaCore

/// Storage and sync problems where they can't be missed: at the top of every tab on iPhone and
/// iPad and of the Mac window's page, right under the navigation bar (which keeps its title and
/// buttons). Red when Nina runs on an empty temporary store (nothing typed is
/// kept), orange when it doesn't sync – this device only, not signed in to iCloud, iCloud full, or
/// a sync error that has lasted a day (`NinaStorageNotice` decides). Each links to Settings
/// (iCloud & Data, App Log). Nothing shows while all is well, and never in the demo – except for
/// `-DemoScreen banner`, which shows the red one for a screenshot.
struct StorageBanner: View {
    @Environment(AppModel.self) private var app
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let notice = notice(at: context.date) {
                StorageBannerRow(notice: notice) { showSettings() }
            }
        }
        .onChange(of: app.sync.state, initial: true) { _, state in
            StorageBannerClock.record(state)
        }
    }

    private func notice(at now: Date) -> NinaStorageNotice? {
        if app.launch.isDemo, app.launch.screen == "banner" {
            return NinaStorageNotice.current(state: SyncState(mode: .memory(reason: nil)), errorSince: nil, now: now, appName: AppInfo.name)
        }
        return NinaStorageNotice.current(state: app.sync.state, errorSince: StorageBannerClock.errorSince, now: now,
                                         appName: AppInfo.name)
    }

    private func showSettings() {
        #if os(macOS)
        MacSettingsTab.select(.data) // iCloud & Data and the App Log are on the Data tab
        openSettings()
        #else
        app.present(.settings)
        #endif
    }
}

/// When the current sync error was first seen, on this device only (UserDefaults, never synced).
enum StorageBannerClock {
    static let key = "nina.sync.errorSince"

    static var errorSince: Date? {
        UserDefaults.standard.object(forKey: key) as? Date
    }

    static func record(_ state: SyncState) {
        let before = errorSince
        let after = NinaSyncErrorClock.update(before, state: state, now: Date())
        guard after != before else { return }
        if let after {
            UserDefaults.standard.set(after, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// The banner itself: white on the alert red when nothing is saved (the light-mode red in dark mode
/// too, where white still reads at 4.9 : 1), a warm tint of `outside` otherwise – opaque, so the
/// list scrolling under it never shows through. The one place in Nina that is meant to be loud.
private struct StorageBannerRow: View {
    let notice: NinaStorageNotice
    let showSettings: () -> Void

    private var isCritical: Bool { notice.level == .critical }
    private var textColor: Color { isCritical ? .white : .primary }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isCritical ? "exclamationmark.octagon.fill" : "exclamationmark.icloud.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(isCritical ? Color.white : NinaColor.outside)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(notice.title)
                    .font(.subheadline.weight(.semibold))
                message
                Button(action: showSettings) {
                    Text("Open Settings")
                        .font(NinaFont.label)
                        .underline()
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(textColor)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { bannerFill }
    }

    /// iPhone and iPad: always whole. The Mac: at most four lines – the window takes its smallest
    /// size from the content, and a text that must stay whole at any width asked for a window
    /// taller than the screen (the page slid up under the toolbar, the sidebar looked empty).
    @ViewBuilder
    private var message: some View {
        #if os(macOS)
        Text(notice.message)
            .font(NinaFont.note)
            .lineLimit(4)
        #else
        Text(notice.message)
            .font(NinaFont.note)
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }

    @ViewBuilder
    private var bannerFill: some View {
        if isCritical {
            Color(hex: NinaPalette.alert.light)
        } else {
            ZStack {
                // The page's colour (the Mac: its window colour, as before).
                Rectangle().fill(NinaColor.screen)
                NinaColor.outside.opacity(0.18)
            }
        }
    }
}

extension View {
    /// The storage banner as a bar under the navigation bar of the page it is on (nothing when all
    /// is well). Put it on the root page inside a NavigationStack, not on the stack: outside, the
    /// banner sat on top of the bar and hid its title and buttons (the round-5 fix).
    /// iPhone and iPad: a `safeAreaBar`, the list scrolling under it. The Mac: the banner simply
    /// stacked above the page – in the Mac shots the bar left the page scrolled away under the
    /// toolbar and the sidebar empty.
    @ViewBuilder
    func storageBannerBar() -> some View {
        #if os(macOS)
        VStack(spacing: 0) {
            StorageBanner()
            self
        }
        #else
        safeAreaBar(edge: .top, spacing: 0) {
            StorageBanner()
        }
        #endif
    }
}
