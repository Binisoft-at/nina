import Foundation

// "Nina calls you" (docs/CALL.md): when the check-in may switch the microphone on. Two rules keep
// the audio engine from stopping the app (it raises an exception Swift can't catch, so there is no
// error to show – the app is just gone):
// - The microphone's tap goes on only with a real format (more than 0 Hz, at least one channel)
//   at the hardware's own sample rate. Without a microphone, in the background, or right after
//   the audio route changed (AirPods in or out, Nina's voice on Bluetooth), the engine can report
//   0 Hz or a rate the hardware no longer has. Then the check-in shows its microphone problem.
// - The engine starts only while Nina is the active app. Right after a notification or the alarm
//   opened Nina, or a system question (microphone, speech recognition) was just answered, she may
//   not be active yet: the check-in waits a moment (`activeWait`). Still not active, the turn goes
//   to the keyboard – as when Nina goes to the background while she listens – and Talk listens
//   again.

public enum CallMicrophone {
    /// An audio format as plain values: samples a second and channels.
    public struct Format: Equatable, Sendable {
        public var sampleRate: Double
        public var channels: Int

        public init(sampleRate: Double, channels: Int) {
            self.sampleRate = sampleRate
            self.channels = channels
        }

        /// More than 0 Hz and at least one channel.
        public var isReal: Bool { sampleRate > 0 && sampleRate.isFinite && channels > 0 }
    }

    /// The tap can go on the microphone with `tap` (the input node's output format): both formats
    /// are real and the sample rates are the same (a tap at any other rate stops the app).
    public static func canTap(_ tap: Format, hardware: Format) -> Bool {
        tap.isReal && hardware.isReal && tap.sampleRate == hardware.sampleRate
    }

    /// Where the app is, as the check-in sees it.
    public enum AppState: Equatable, Sendable {
        case active, inactive, background
    }

    /// What the check-in does about listening now.
    public enum Step: Equatable, Sendable {
        /// Nina is the active app: the microphone may start.
        case listen
        /// Not active yet: look again in a moment (`checkEvery`).
        case wait
        /// Still not active after `activeWait`: the keyboard for this turn.
        case keyboard
    }

    /// How long the check-in waits for Nina to become the active app (seconds).
    public static let activeWait: TimeInterval = 3
    /// How often it looks while it waits (seconds).
    public static let checkEvery: TimeInterval = 0.1

    /// Listen now, wait, or the keyboard – `waited` seconds after the microphone was first wanted.
    public static func step(_ state: AppState, waited: TimeInterval) -> Step {
        if state == .active { return .listen }
        return waited < activeWait ? .wait : .keyboard
    }
}
