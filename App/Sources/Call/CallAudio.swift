#if os(iOS)
import AVFoundation
import Speech
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): the check-in's audio on iPhone and iPad. One
// play-and-record session in voice-chat mode for the whole check-in – AirPods and other Bluetooth
// headsets work for both ways, the loudspeaker otherwise. Turn-taking is the flow's (NinaCore
// `CallFlow`): Nina never listens while she speaks, so her voice isn't heard as the person's words.
// The session is given back when the check-in ends, so music that was playing resumes.

@MainActor
final class CallAudio {
    /// The session is set up and active.
    private(set) var isActive = false
    /// A phone call or Siri took the audio: the check-in ends.
    var onInterrupted: (() -> Void)?
    private var observer: NSObjectProtocol?

    /// Sets up and starts the session once; false when the system refuses it.
    @discardableResult
    func activate() -> Bool {
        guard !isActive else { return true }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .voiceChat,
                                    options: [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker])
            try session.setActive(true)
        } catch {
            AppLog.warning("Check-in: audio session refused (\((error as NSError).code))", category: "call")
            return false
        }
        isActive = true
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: session,
                                                          queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .began else { return }
            Task { @MainActor in self?.onInterrupted?() }
        }
        return true
    }

    /// Gives the audio back to other apps.
    func deactivate() {
        guard isActive else { return }
        isActive = false
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Whether the check-in may use the microphone and speech recognition (the system's questions).
enum CallPermissions {
    enum Answer: Equatable {
        case unknown, granted, denied
    }

    static var microphone: Answer {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .unknown
        }
    }

    static var speech: Answer {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: .granted
        case .denied, .restricted: .denied
        default: .unknown
        }
    }

    /// Asks for whatever wasn't answered yet (each system question once); the answers then stand.
    static func ask() async -> (microphone: Answer, speech: Answer) {
        var mic = microphone
        if mic == .unknown {
            let granted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
                AVAudioApplication.requestRecordPermission { granted in continuation.resume(returning: granted) }
            }
            mic = granted ? .granted : .denied
        }
        var words = speech
        if words == .unknown {
            let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
                SFSpeechRecognizer.requestAuthorization { status in continuation.resume(returning: status) }
            }
            words = status == .authorized ? .granted : .denied
        }
        return (mic, words)
    }

    /// What stops talking before the check-in starts (nil: nothing, or not asked yet).
    static var problem: CallFlow.Problem? {
        if microphone == .denied { return .noMicrophone }
        if speech == .denied { return .noSpeechRecognition }
        return nil
    }
}
#endif
