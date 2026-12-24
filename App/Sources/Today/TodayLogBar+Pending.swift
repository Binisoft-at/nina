import SwiftUI
import NinaCore

// PENDING (round 10, wave 2) – a stand-in until the call (C2) lands. Delete this file when it does:
// C2 brings `AppModel.startCall(reason:)` with `AppSheet.call(reason:)`, and the 🎙 button on
// Today's log field (`TodayLogBar`) calls it as it is. Until then 🎙 stays hidden: C2 sets
// `TodayLogBar.showsCall` to true. (P2's `openPhotoLog(day:meal:)` is in AppModel+PhotoLog.swift.)

extension AppModel {
    /// Stand-in for C2's call: Ask Nina with the reason as the question.
    func startCall(reason: String?) {
        askNina(reason)
    }
}
