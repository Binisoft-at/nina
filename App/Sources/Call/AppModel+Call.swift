import SwiftUI
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): starting a check-in. iPhone and iPad open the check-in
// screen (`AppSheet.call(reason:)`, `CallView`); the Mac can't talk in this version, so a check-in
// link or button there opens Log Food instead. How the screen was reached decides how it starts
// (NinaCore `CallFlow.Origin`): a link – `nina://call`, or a tap on the check-in notification
// itself – shows the Start screen and never opens the microphone by itself; "Talk to Nina" on the
// notification and the app's own 🎙 start at once.
//
// Build 85: with Ask Nina ready, Talk to Nina opens Ask Nina in voice mode instead – one screen
// to type or talk (`AskNinaVoice`, `talkInAskNina`); the check-in screen is the fallback without
// Ask Nina, and there it answers questions about the day from the diary (NinaCore `CallQuestion`).

/// How the next check-in screen was reached (set by `startCall`, taken once by `CallSheet`).
@MainActor
enum CallLaunch {
    private static var origin: CallFlow.Origin = .button
    private static var demo: CallDemo?
    /// When Talk to Nina was tapped on the check-in notification (its link follows).
    private static var talkAt: Date?

    /// Talk to Nina on the notification: the link that follows starts at once.
    static func talkTapped(now: Date = Date()) {
        talkAt = now
    }

    /// A check-in link's origin: `.notification` right after Talk to Nina, else `.link` (Start).
    static func linkOrigin(now: Date = Date()) -> CallFlow.Origin {
        let tapped = Self.talkAt
        Self.talkAt = nil
        return CallFlow.Origin.ofLink(talkTappedAt: tapped, now: now)
    }

    static func set(_ origin: CallFlow.Origin, demo: CallDemo? = nil) {
        self.origin = origin
        self.demo = demo
    }

    /// The origin and demo step for the screen now opening (then back to the app's own button).
    static func take() -> (origin: CallFlow.Origin, demo: CallDemo?) {
        defer {
            origin = .button
            demo = nil
        }
        return (origin, demo)
    }
}

/// The check-in screenshots (`-Demo -DemoScreen call-…`): made-up words at the evening check-in's
/// time, no microphone, no network.
enum CallDemo: String, CaseIterable {
    /// The Start screen of a link.
    case ready = "call-ready"
    /// Listening, half way through what was eaten.
    case listening = "call-listening"
    /// Nina's suggestion for dinner and a snack, read back.
    case review = "call-review"
    /// No microphone permission: the keyboard and Settings.
    case error = "call-error"
    /// Build 85: the fallback without Ask Nina, answering "How many calories do I have left?".
    case question = "call-question"
}

extension AppModel {
    /// Opens a check-in (iPhone, iPad); the Mac opens Log Food. `origin`: `.link` for nina://call
    /// and the notification's own tap, `.notification` for its Talk to Nina, `.button` in the app.
    func startCall(reason: String?, origin: CallFlow.Origin = .button) {
        #if os(iOS)
        if case .call? = sheet { return }
        // Build 85: one screen to type or talk – Ask Nina in voice mode, when it's ready.
        if talkInAskNina(reason: reason, origin: origin) { return }
        CallLaunch.set(origin)
        // A link's reason is anyone's text: the log names only the known ones.
        let why = reason.map { CallPlan.Reason(rawValue: $0)?.rawValue ?? "other" }
        AppLog.notice("Check-in: opening (\(origin.rawValue)\(why.map { ", " + $0 } ?? ""))", category: "call")
        present(.call(reason: reason))
        #else
        openComposer(.elsewhere)
        #endif
    }

    /// `-DemoScreen call-ready`, `call-listening`, `call-review`, `call-error`, `call-question`,
    /// `call-settings` and `ask-voice` (iPhone and iPad); false for any other screen, and on the Mac.
    func demoScreenCall(_ screen: String) -> Bool {
        #if os(iOS)
        guard launch.isDemo else { return false }
        if screen == "call-settings" {
            sheet = .callSettings
            return true
        }
        if screen == "ask-voice" {
            // Build 85: the evening check-in in Ask Nina – the opening said, Nina listening to
            // made-up words (no microphone, no network).
            demoMinutes = CallSettings.defaultMinutes
            AskNina.demoStartsEmpty = true
            AskNinaVoice.demoHears = true
            AskNinaVoice.demo.enqueue(.talk(origin: .notification, reason: nil), app: self)
            sheet = .aiChat
            return true
        }
        guard let demo = CallDemo(rawValue: screen) else { return false }
        // The evening check-in's time, whenever the CI Mac runs.
        demoMinutes = CallSettings.defaultMinutes
        CallLaunch.set(demo == .ready ? .link : .button, demo: demo)
        sheet = .call(reason: nil)
        return true
        #else
        return false
        #endif
    }
}

/// `AppSheet.call(reason:)`: the check-in on iPhone and iPad.
struct CallSheet: View {
    let reason: String?

    var body: some View {
        #if os(iOS)
        CallView(reason: reason)
        #else
        CallOnlyOnPhone()
        #endif
    }
}

/// `AppSheet.callSettings`: Settings → Check-ins with Nina on its own.
struct CallSettingsSheet: View {
    var body: some View {
        #if os(iOS)
        NavigationStack { CallSettingsView(showsDone: true) }
        #else
        CallOnlyOnPhone()
        #endif
    }
}

#if os(macOS)
/// The Mac: check-ins are on iPhone and iPad; Log Food is here.
private struct CallOnlyOnPhone: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: NinaSpace.l) {
            Text("Check-ins with Nina are on iPhone and iPad")
                .font(NinaFont.cardTitle)
            Text("Tell Nina what you ate in Log Food – type it like a message.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
            HStack(spacing: NinaSpace.m) {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Log Food") { app.openComposer(.elsewhere) }
                    .keyboardShortcut(.defaultAction)
                    .ninaPrimaryAction()
            }
        }
        .multilineTextAlignment(.center)
        .padding(NinaSpace.xxl)
        .frame(minWidth: 420)
    }
}
#endif
