#if os(iOS)
import WidgetKit
import SwiftUI
import AppIntents
import NinaCore

// Controls for Control Center, the Lock Screen and the Action button (iOS 18 and later; watchOS 26
// shows them on the wrist too). Log Food, Weigh In, Scan Barcode and Quick Calories open Nina at
// the right place; Add Water adds a glass without opening Nina (the app applies it in the
// background, Shared/Store/WidgetActions.swift) and shows today's water. The intents are compiled
// into the app and this extension; the app runs them.

/// Every control, in one bundle the widget bundle includes.
struct NinaControlsBundle: WidgetBundle {
    var body: some Widget {
        NinaLogFoodControl()
        NinaWeighInControl()
        NinaAddWaterControl()
        NinaScanControl()
        NinaQuickCaloriesControl()
        NinaCheckControl()
        NinaFavoriteControl()
    }
}

/// "Log Food": opens Nina at Log Food.
struct NinaLogFoodControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NinaControl.logFood") {
            ControlWidgetButton(action: NinaOpenLogFoodIntent()) {
                Label("Log Food", systemImage: "fork.knife")
            }
        }
        .displayName("Log Food")
        .description("Opens Nina at Log Food for the meal that fits the time.")
    }
}

/// "Weigh In": opens Nina at the weigh-in sheet.
struct NinaWeighInControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NinaControl.weighIn") {
            ControlWidgetButton(action: NinaOpenWeighInIntent()) {
                Label("Weigh In", systemImage: "scalemass.fill")
            }
        }
        .displayName("Weigh In")
        .description("Opens Nina at the weigh-in.")
    }
}

/// "Add Water": a glass of water (your glass size) without opening Nina; the control shows how
/// much today has.
struct NinaAddWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: WidgetKinds.waterControl, provider: WaterControlValue()) { (water: String) in
            ControlWidgetButton(action: NinaControlAddWaterIntent()) {
                Label(water, systemImage: "drop.fill")
            }
        }
        .displayName("Add Water")
        .description("Adds a glass of water (your glass size) without opening Nina.")
    }
}

/// Today's water for the Add Water control ("1.25 l"), with the taps that wait for the app.
struct WaterControlValue: ControlValueProvider {
    var previewValue: String { "Add Water" }

    func currentValue() async throws -> String {
        let now = Date()
        guard let stored = WidgetBridge.read() else { return "Add Water" }
        // Today's day first (an older file empties), then the taps that wait for the app.
        let snapshot = stored.current(now: now).applying(WidgetBridge.pendingActions(now: now), last: WidgetBridge.lastAction())
        return "Add Water · \(Fmt.volume(snapshot.water))"
    }
}

/// "Scan Barcode": opens Nina at the barcode scanner (nina://scan).
struct NinaScanControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NinaControl.scan") {
            ControlWidgetButton(action: NinaOpenScanIntent()) {
                Label("Scan Barcode", systemImage: "barcode.viewfinder")
            }
        }
        .displayName("Scan Barcode")
        .description("Opens Nina at the barcode scanner, ready to scan a package.")
    }
}

/// "Quick Calories": opens Nina at Quick Calories (nina://quick).
struct NinaQuickCaloriesControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NinaControl.quick") {
            ControlWidgetButton(action: NinaOpenQuickCaloriesIntent()) {
                Label("Quick Calories", systemImage: "flame")
            }
        }
        .displayName("Quick Calories")
        .description("Opens Nina at Quick Calories, to log a number of calories.")
    }
}
#endif
