import SwiftUI
import NinaCore

/// Settings → Thalia, in German (the owner's choice; the rest of Nina is English): the switch "An
/// Thalia liefern" – one setting for all devices –, when this device last wrote the day values, and
/// the hint. Off empties the values once on every device; on writes them all again at once
/// (docs/THALIA.md). `ThaliaDelivery` (App/Sources/Services/ThaliaExchange.swift) does the work.
struct ThaliaSettingsSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let thalia = app.thalia
        Section {
            Toggle(isOn: Binding(get: { thalia.isOn }, set: { thalia.setDeliver($0) })) {
                SettingsTileRow("An Thalia liefern", symbol: "arrow.up.forward.app.fill", hue: .app, detail: thalia.statusText)
            }
            .tint(NinaColor.actionFill)
        } header: {
            Text("Thalia")
                .info(SettingsInfo.thalia.title, SettingsInfo.thalia.text)
        } footer: {
            Text("Thalia übernimmt die Werte, sobald Thalia auf diesem Gerät geöffnet wird.")
        }
        .ninaRowSurface()
        // Switched on another device: shows (and empties or writes) right away.
        .onAppear { thalia.checkSwitch() }
    }
}
