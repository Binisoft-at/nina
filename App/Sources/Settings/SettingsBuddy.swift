import SwiftUI
import BinisoftKit
import NinaCore

// Settings → the look (iPhone and iPad: Settings; the Mac: General) – Appearance and "Nina on
// screen" (full, compact or quiet: `BuddyPresence`, one setting for all devices in the synced
// settings) – and the About header: Nina, "Your Nutrition Buddy", the version, with the figure
// unless Nina on screen is Quiet.

/// Appearance and Nina on screen, with one sentence per presence in the footer.
struct SettingsLookSection: View {
    var body: some View {
        Section {
            AppearancePicker()
            BuddyPresencePicker()
        } footer: {
            Text(BuddyPresencePicker.footer)
        }
        .ninaRowSurface()
    }
}

/// "Nina on screen": Full, Compact, Quiet. Saved in the synced settings, so every device follows.
struct BuddyPresencePicker: View {
    @Environment(AppModel.self) private var app
    /// A choice just made: shown at once, until the settings read after the save catch up.
    @State private var picked: BuddyPresence?

    var body: some View {
        let current = picked ?? BuddyPresence.current(app)
        Picker("Nina on screen", selection: Binding(get: { current }, set: { (value: BuddyPresence) in
            picked = value
            app.store.updateSyncedSettings { $0.buddyPresence = value }
        })) {
            ForEach(BuddyPresence.allCases, id: \.self) { (presence: BuddyPresence) in
                Text(presence.title).tag(presence)
            }
        }
        .onChange(of: app.settings.synced.buddyPresence) { _, _ in picked = nil }
    }

    /// Under the section: what each choice does.
    static var footer: String {
        BuddyPresence.allCases.map { "\($0.title): \($0.detail)" }.joined(separator: " ")
    }
}

/// The top of About: Nina (the figure, 64 pt – not when Nina on screen is Quiet), the name, "Your
/// Nutrition Buddy" and the version. One element for VoiceOver.
struct SettingsAboutHeader: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let showsFigure = BuddyPresence.current(app).showsFigure
        // The figure above the words at the accessibility sizes, so the name keeps one line.
        let layout: AnyLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: NinaSpace.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: NinaSpace.l))
        layout {
            if showsFigure {
                NinaBuddyAvatar(size: 64)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(AppInfo.name)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text("Your Nutrition Buddy")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                Text("Version \(AppVersion.main.display)")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, NinaSpace.xs)
        .accessibilityElement(children: .combine)
    }
}
