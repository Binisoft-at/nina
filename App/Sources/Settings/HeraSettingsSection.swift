import SwiftUI
import NinaCore

/// Settings → Hera (round 10, English): the switch "Deliver to Hera" – one setting for all devices,
/// like Thalia's –, when this device last wrote the score file, and in plain words what goes where.
/// The switch is off (and can't be turned on) while "Show nutrition score" is off: then nothing goes
/// to Hera. `HeraDelivery` (App/Sources/Services/HeraDelivery.swift) does the work; docs/HERA.md.
struct HeraSettingsSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let hera = app.hera
        Section {
            Toggle(isOn: Binding(get: { hera.delivers }, set: { hera.setDeliver($0) })) {
                SettingsTileRow("Deliver to Hera", symbol: "heart.text.square.fill", hue: .app, detail: hera.statusText)
            }
            .tint(NinaColor.actionFill)
            .disabled(!hera.scoreShown)
        } header: {
            Text("Hera")
                .info(SettingsInfo.hera.title, SettingsInfo.hera.text)
        } footer: {
            Text(HeraSettingsSection.footer)
        }
        .ninaRowSurface()
        // Switched on another device: shows (and writes or removes) right away.
        .onAppear { hera.checkSwitch() }
        // "Show nutrition score" switched here (or either switch arrived from iCloud): the row follows
        // at once instead of after the next pass.
        .onChange(of: app.settings.synced.nutritionScore) { hera.checkSwitch() }
        .onChange(of: app.settings.synced.heraDeliver) { hera.checkSwitch() }
    }

    static let footer = "Each day's nutrition score with its parts goes into a folder on this device that Binisoft's apps share, where Hera reads it. While An Thalia liefern is on, Hera also reads the day values there. Nothing from Apple Health."
}

extension SettingsInfo {
    /// Settings → Hera.
    static let hera: Item = (
        title: "Hera",
        text: "Hera, Binisoft's health app, can use your nutrition score. Nina leaves the scores of the last 62 days on this device for it. While An Thalia liefern is on, Hera also reads the day values Nina leaves for Thalia: fiber, caffeine, your first and last meal, your targets and more. Never anything from Apple Health. The switch counts for all your devices."
    )
}
