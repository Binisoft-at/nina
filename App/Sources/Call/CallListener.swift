#if os(iOS)
import AVFoundation
import Speech
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): hearing the person – speech becomes text on this
// device only (`requiresOnDeviceRecognition`; never Apple's servers, never a recording), in the
// check-in's language with the device's own variant first and the usual ones after it (de-AT →
// de-DE → de-CH). The person's own foods and recent ones help it hear food names
// (`contextualStrings`, NinaCore `CallWords.recognitionHints`). Without on-device recognition for
// the language, the check-in goes on with the keyboard. The App Log never gets the words.

/// What the check-in hears with (the demo hears nothing).
@MainActor
protocol CallHearing: AnyObject {
    /// The words so far (`isFinal`: the recognizer is done with them).
    var onHeard: ((String, Bool) -> Void)? { get set }
    /// The microphone's level, 0…1.
    var onLevel: ((Double) -> Void)? { get set }
    var onFailed: ((CallFlow.Problem) -> Void)? { get set }
    func start(language: CallLanguage, hints: [String])
    func stop()
}

/// The demo and the screenshots: no microphone.
@MainActor
final class SilentHearing: CallHearing {
    var onHeard: ((String, Bool) -> Void)?
    var onLevel: ((Double) -> Void)?
    var onFailed: ((CallFlow.Problem) -> Void)?
    func start(language: CallLanguage, hints: [String]) {}
    func stop() {}
}

/// SFSpeechRecognizer on the device, fed by the audio engine's microphone.
@MainActor
final class SpeechHearing: CallHearing {
    var onHeard: ((String, Bool) -> Void)?
    var onLevel: ((Double) -> Void)?
    var onFailed: ((CallFlow.Problem) -> Void)?

    /// A fresh one for every turn (`start`): its microphone format is the hardware's as it is now,
    /// not the one before Nina spoke or the audio route changed (AirPods in or out).
    private var engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    /// The running recognition's request, fed from the audio thread.
    private let box = RequestBox()
    private var task: SFSpeechRecognitionTask?
    /// Words a finished recognition already gave this turn (a long turn may take more than one).
    private var earlier = ""
    private var language: CallLanguage = .english
    private var hints: [String] = []
    /// Counts turns: a late answer of an earlier one is ignored.
    private var turn = 0
    /// Recognitions in a row that ended with an error and no words.
    private var failures = 0
    /// The microphone's tap is on (the input node is touched only then).
    private var tapInstalled = false

    /// The first locale of the language this device can recognize on the device itself.
    static func recognizer(for language: CallLanguage) -> SFSpeechRecognizer? {
        let device = Locale.current.identifier
        for identifier in language.recognitionLocales(device: device) {
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: identifier)) else { continue }
            if recognizer.supportsOnDeviceRecognition { return recognizer }
        }
        return nil
    }

    /// The language can be heard here without a server (Settings' "ready" line, `speechReady`).
    static func canHear(_ language: CallLanguage) -> Bool {
        recognizer(for: language) != nil
    }

    func start(language: CallLanguage, hints: [String]) {
        stop()
        turn += 1
        earlier = ""
        failures = 0
        self.language = language
        self.hints = hints
        guard let recognizer = Self.recognizer(for: language), recognizer.isAvailable else {
            onFailed?(.noSpeechRecognition)
            return
        }
        self.recognizer = recognizer
        // `stop()` above took the tap off the last turn's engine.
        engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let hardware = input.inputFormat(forBus: 0)
        // A tap with 0 Hz, no channels or a rate the hardware no longer has stops the app (an
        // exception Swift can't catch): the check-in shows its microphone problem instead.
        guard CallMicrophone.canTap(Self.plain(format), hardware: Self.plain(hardware)) else {
            AppLog.warning("Check-in: no usable microphone format (\(Int(format.sampleRate)) Hz × \(format.channelCount), "
                           + "hardware \(Int(hardware.sampleRate)) Hz × \(hardware.channelCount))", category: "call")
            onFailed?(.noMicrophone)
            return
        }
        guard beginRecognition() else { return }
        let current = turn
        input.installTap(onBus: 0, bufferSize: 1024, format: format,
                         block: Self.tap(box: box, level: { [weak self] level in
                             Task { @MainActor in
                                 guard let self, self.turn == current else { return }
                                 self.onLevel?(level)
                             }
                         }))
        tapInstalled = true
        engine.prepare()
        do {
            try engine.start()
        } catch {
            AppLog.warning("Check-in: microphone didn't start (\((error as NSError).code))", category: "call")
            stop()
            onFailed?(.noMicrophone)
        }
    }

    /// A new recognition for this turn (the first one, or after a finished one).
    @discardableResult
    private func beginRecognition() -> Bool {
        guard let recognizer else { return false }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.contextualStrings = hints
        box.set(request)
        let current = turn
        task = recognizer.recognitionTask(with: request, resultHandler: Self.results { [weak self] text, isFinal, failed in
            Task { @MainActor in
                guard let self, self.turn == current else { return }
                self.handle(text: text, isFinal: isFinal, failed: failed)
            }
        })
        return true
    }

    private func handle(text: String?, isFinal: Bool, failed: Bool) {
        if let text {
            failures = 0
            let words = [earlier, text].filter { !$0.isEmpty }.joined(separator: " ")
            onHeard?(words, isFinal)
            if isFinal {
                // The recognizer stopped by itself mid-turn: what it heard stays, it hears on.
                earlier = words
                beginRecognition()
            }
            return
        }
        if failed {
            // Silence ends a recognition with an error: it starts again, and the flow's silence
            // rule decides when the turn is over. Errors one after the other mean it can't hear.
            failures += 1
            guard failures < 3 else {
                AppLog.notice("Check-in: speech recognition failed three times", category: "call")
                stop()
                onFailed?(.noSpeechRecognition)
                return
            }
            beginRecognition()
        }
    }

    func stop() {
        turn += 1
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        box.set(nil)?.endAudio()
        task?.cancel()
        task = nil
        onLevel?(0)
    }

    /// An audio format as NinaCore's plain values.
    private static func plain(_ format: AVAudioFormat) -> CallMicrophone.Format {
        CallMicrophone.Format(sampleRate: format.sampleRate, channels: Int(format.channelCount))
    }

    /// The microphone's tap (the audio thread): the buffer goes to the recognition, its level to `level`.
    nonisolated private static func tap(box: RequestBox, level: @escaping @Sendable (Double) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            box.append(buffer)
            level(Self.level(of: buffer))
        }
    }

    /// The recognizer's answers as plain values (its queue): the words, final, failed.
    nonisolated private static func results(_ report: @escaping @Sendable (String?, Bool, Bool) -> Void)
        -> @Sendable (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            report(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil && result == nil)
        }
    }

    /// The buffer's loudness, 0…1 (RMS on a −50…0 dB scale).
    nonisolated static func level(of buffer: AVAudioPCMBuffer) -> Double {
        guard let channel = buffer.floatChannelData?[0] else { return 0 }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<count { sum += channel[index] * channel[index] }
        let rms = sqrt(sum / Float(count))
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(Double(rms))
        return min(1, max(0, (decibels + 50) / 50))
    }
}
/// The recognition request the microphone's tap feeds; set and read under a lock.
final class RequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    /// Sets the request; returns the one before it.
    @discardableResult
    func set(_ new: SFSpeechAudioBufferRecognitionRequest?) -> SFSpeechAudioBufferRecognitionRequest? {
        lock.lock()
        defer { lock.unlock() }
        let old = request
        request = new
        return old
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let current = request
        lock.unlock()
        current?.append(buffer)
    }
}
#endif
