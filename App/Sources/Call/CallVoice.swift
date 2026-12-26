#if os(iOS)
import AVFoundation
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): Nina's voice. ElevenLabs speaks only when it is chosen
// in Settings → Check-ins with Nina and allowed there (one step: choosing it asks for its own
// consent), a key is saved (the shared Binisoft key – another app's key is no consent) and Nina
// picked a voice and a speech model from the account's lists (NinaCore `CallVoiceChoice`,
// `ElevenLabsVoice.picks`); else the device's voice speaks. Each sentence
// is fetched once: the sound is kept in Caches by `ElevenLabsVoice.Speech.fileName`, so "Done –
// it's in your diary." never costs characters twice. Whenever ElevenLabs can't answer in time, the
// device's voice says the line; a problem that would hit every line (a wrong key, no characters
// left) hands the rest of the check-in to the device's voice (`CallFlow.Event.voiceFailed`).
// Only the sentence's text goes to ElevenLabs – never the person's voice, Health values or photos.

@MainActor
final class CallVoice: NSObject {
    /// The line was said (or stopped by the person's tap – then not).
    var onFinished: (() -> Void)?
    /// ElevenLabs won't work for the rest of the check-in: the flow switches to the device's voice.
    var onVoiceFailed: (() -> Void)?
    /// Why ElevenLabs last didn't speak (Settings shows it under "Hear Nina"); nil after it spoke.
    private(set) var lastProblem: ElevenLabsVoice.Problem?

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var fetch: Task<Void, Never>?
    private var choice: CallVoiceChoice = .device
    private var key: String?
    /// Counts lines: a late "finished" of an earlier one is ignored.
    private var line = 0
    private var utterance: ObjectIdentifier?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// The voice for this check-in (read once at its start).
    func configure(_ choice: CallVoiceChoice, key: String?) {
        self.choice = choice
        self.key = key
    }

    /// The device's voice for the rest of the check-in.
    func useDeviceVoice() {
        choice = .device
    }

    var usesDeviceVoice: Bool { choice == .device }

    func speak(_ callLine: CallLine) {
        stop()
        line += 1
        let current = line
        guard case .elevenLabs(let voice, let model) = choice, let key else {
            speakOnDevice(callLine)
            return
        }
        let speech = ElevenLabsVoice.Speech(text: callLine.spoken, voice: voice, model: ElevenLabsVoice.Model(id: model))
        if let file = Self.cached(speech) {
            play(file, line: current, fallback: callLine)
            return
        }
        fetch = Task { [weak self] in
            let result = await Self.download(speech, key: key)
            guard let self, !Task.isCancelled, self.line == current else { return }
            switch result {
            case .success(let file):
                self.lastProblem = nil
                self.play(file, line: current, fallback: callLine)
            case .failure(let problem):
                self.lastProblem = problem
                AppLog.notice("Check-in: ElevenLabs didn't speak (\(Self.logName(problem)))", category: "call")
                if problem.stopsEverything {
                    self.choice = .device
                    self.onVoiceFailed?()
                } else {
                    self.speakOnDevice(callLine)
                }
            }
        }
    }

    func stop() {
        line += 1
        fetch?.cancel()
        fetch = nil
        player?.stop()
        player = nil
        utterance = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    // MARK: The device's voice

    private func speakOnDevice(_ callLine: CallLine) {
        let utterance = AVSpeechUtterance(string: callLine.spoken)
        utterance.voice = Self.deviceVoice(callLine.language)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        self.utterance = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
    }

    /// The best installed voice for the language (premium or enhanced before the default one).
    static func deviceVoice(_ language: CallLanguage) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        for code in language.systemVoiceLanguages {
            let fitting = voices.filter { $0.language == code }
            if let best = fitting.max(by: { $0.quality.rawValue < $1.quality.rawValue }) { return best }
        }
        return AVSpeechSynthesisVoice(language: language.systemVoiceLanguages.first ?? language.rawValue)
    }

    fileprivate func deviceFinished(_ id: ObjectIdentifier) {
        guard utterance == id else { return }
        utterance = nil
        onFinished?()
    }

    // MARK: ElevenLabs

    private func play(_ file: URL, line current: Int, fallback: CallLine) {
        guard let player = try? AVAudioPlayer(contentsOf: file) else {
            try? FileManager.default.removeItem(at: file)
            speakOnDevice(fallback)
            return
        }
        player.delegate = self
        self.player = player
        if !player.play() { speakOnDevice(fallback) }
    }

    fileprivate func playerFinished(_ id: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == id else { return }
        self.player = nil
        onFinished?()
    }

    /// Caches/NinaVoice: sounds can be fetched again, so they may go when space is short.
    nonisolated static var cacheFolder: URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = caches.appendingPathComponent("NinaVoice", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The sentences of earlier check-ins (they name meals, foods and kcal) go after a day: swept
    /// when a check-in starts. Nina's fixed lines are fetched again then – a few characters.
    nonisolated static let cacheKeptFor: TimeInterval = 24 * 60 * 60

    nonisolated static func sweepCache(now: Date = Date()) {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let folder = caches.appendingPathComponent("NinaVoice", isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            let changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if now.timeIntervalSince(changed) > cacheKeptFor { try? FileManager.default.removeItem(at: file) }
        }
    }

    /// Every cached sentence: when the ElevenLabs key is removed or this device's voice is chosen.
    nonisolated static func clearCache() {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        try? FileManager.default.removeItem(at: caches.appendingPathComponent("NinaVoice", isDirectory: true))
    }

    nonisolated static func cached(_ speech: ElevenLabsVoice.Speech) -> URL? {
        guard let file = cacheFolder?.appendingPathComponent(speech.fileName),
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
    }

    /// Fetches one sentence (12 s at most) and keeps it in the cache.
    nonisolated static func download(_ speech: ElevenLabsVoice.Speech, key: String) async -> Result<URL, ElevenLabsVoice.Problem> {
        guard let request = speech.request(apiKey: key) else { return .failure(.tooLong) }
        do {
            let (data, status) = try await send(request)
            if let problem = ElevenLabsVoice.Problem.from(status: status, body: data, audio: true) { return .failure(problem) }
            guard let folder = cacheFolder else { return .failure(.noAudio) }
            let file = folder.appendingPathComponent(speech.fileName)
            try data.write(to: file, options: .atomic)
            return .success(file)
        } catch let error as URLError {
            return .failure(error.code == .timedOut ? .timedOut : .offline)
        } catch {
            return .failure(.offline)
        }
    }

    /// One request to ElevenLabs: its own short timeout, no cookies, nothing cached by URLSession.
    nonisolated static func send(_ request: AIHTTPRequest) async throws -> (Data, Int) {
        var urlRequest = URLRequest(url: request.url, timeoutInterval: ElevenLabsVoice.timeout)
        urlRequest.httpMethod = request.method
        for (name, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: name) }
        urlRequest.httpBody = request.body
        let (data, response) = try await session.data(for: urlRequest)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    nonisolated static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = ElevenLabsVoice.timeout
        configuration.timeoutIntervalForResource = ElevenLabsVoice.timeout * 2
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// The App Log's word for a problem (never the key or the sentence).
    static func logName(_ problem: ElevenLabsVoice.Problem) -> String {
        switch problem {
        case .other(let code): "error \(code)"
        default: String(describing: problem)
        }
    }
}

extension CallVoice: AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.deviceFinished(id) }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in self.playerFinished(id) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in self.playerFinished(id) }
    }
}
#endif
