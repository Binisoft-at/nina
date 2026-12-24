import Foundation
import NinaCore

// Round 10's Today screenshots (`-Demo -DemoScreen <name>`, made-up demo data only, at 12:30):
// - `today` keeps working: the summary card, the compact coach card closed, the meals, the field;
// - `today-coach-open`: the coach card opened in place (every check, the week average, Ask Nina
//   and Body Progress) – the demo never writes the device's open/closed choice;
// - `today-typing`: the log field with "2 eggs and toast" typed and its suggestions above it (they
//   show without the keyboard too, so the shot has them whether the simulator raises it or not).
extension AppModel {
    /// Round 10's Today demo screens; false for any other name (`applyLaunchOptions` goes on).
    func demoScreenToday(_ screen: String) -> Bool {
        switch screen {
        case "today-coach-open":
            prepareTodayDemo(screen)
            return true
        case "today-typing":
            prepareTodayDemo(screen)
            let field = TodayLogField.demo
            field.text = "2 eggs and toast"
            field.showsPanelUnfocused = true
            field.focus()
            return true
        default:
            return false
        }
    }
}
