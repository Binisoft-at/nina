import SwiftUI
import BinisoftKit
import NinaCore

/// Settings → Show nutrition score (round 10): the switch for the score on Your day, its sheet and
/// Insights' card, on all devices (`SyncedSettings.nutritionScore`, no schema change). Off also
/// stops it going to Hera and Thalia (`deliversScoreToHera`, Thalia's facts). On iPhone and iPad
/// right under Goals & Plan and Meals; on the Mac in General, under the diary settings.
struct SettingsScoreSection: View {
    @Environment(AppModel.self) private var app
    /// The value just picked, until the synced settings echo it (they change after the save).
    @State private var flipped: Bool?

    var body: some View {
        let isOn = flipped ?? app.settings.synced.nutritionScore
        Section {
            Toggle(isOn: Binding(get: { isOn }, set: { on in
                flipped = on
                app.store.updateSyncedSettings { $0.nutritionScore = on }
            })) {
                #if os(macOS)
                // The Mac's General tab lists plain rows (no tiles), like the diary settings above it.
                Text(NutritionScoreCopy.settingTitle)
                #else
                SettingsTileRow(NutritionScoreCopy.settingTitle, symbol: "gauge.with.needle", hue: .food)
                #endif
            }
            .tint(NinaColor.actionFill)
        } header: {
            Text(NutritionScoreCopy.scoreName)
                .info(NutritionScoreCopy.scoreName, NutritionScoreCopy.about)
        } footer: {
            Text(NutritionScoreCopy.settingFooter)
        }
        .ninaRowSurface()
        .onChange(of: app.settings.synced.nutritionScore) {
            flipped = nil
        }
    }
}
