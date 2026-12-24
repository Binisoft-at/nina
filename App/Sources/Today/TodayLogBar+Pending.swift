import SwiftUI
import NinaCore

// PENDING (round 10, wave 2) – a stand-in until the photo log (P2) and the call (C2) land. Delete this
// file when they do: P2 brings `AppModel.openPhotoLog(day:meal:)` with `AppSheet.photoLog(day:meal:)`,
// C2 `AppModel.startCall(reason:)` with `AppSheet.call(reason:)`, and both buttons on Today's log
// field (`TodayLogBar`) call them as they are. Until then 📷 opens the barcode scanner (iPhone and
// iPad; the Mac has no camera button) and 🎙 stays hidden: C2 sets `TodayLogBar.showsCall` to true.

extension AppModel {
    /// Stand-in for P2's photo log: the barcode scanner for the day and meal.
    func openPhotoLog(day: DayKey, meal: String?) {
        present(.scanBarcode(day: day, meal: meal))
    }

    /// Stand-in for C2's call: Ask Nina with the reason as the question.
    func startCall(reason: String?) {
        askNina(reason)
    }
}
