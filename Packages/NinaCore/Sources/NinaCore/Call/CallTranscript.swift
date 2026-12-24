import Foundation

// Round 10, the check-in in the app (package C2): the last check-in's words, and which voice
// speaks.
//
// - The transcript is kept on this device only, for the last check-in alone (a new one replaces
//   it): a file in Application Support, left out of device backups. The App Log never gets its
//   text – only counts.
// - ElevenLabs speaks only when its voice is picked AND its own consent line is on AND a key is
//   saved. A key that another Binisoft app saved is no consent to send Nina's sentences there.

/// The words of one check-in, as captions showed them.
public struct CallTranscript: Codable, Equatable, Sendable {
    public enum Speaker: String, Codable, Sendable {
        case nina, person
    }

    public struct Line: Codable, Equatable, Sendable {
        public var speaker: Speaker
        public var text: String
        public var at: Date

        public init(speaker: Speaker, text: String, at: Date) {
            self.speaker = speaker
            self.text = text
            self.at = at
        }
    }

    /// The file's name in Application Support (`Nina/`).
    public static let fileName = "last-check-in.json"
    /// The most lines kept (a check-in that runs long keeps its first ones).
    public static let maxLines = 80
    /// The most characters of one line.
    public static let maxCharacters = 2_000

    public var started: Date
    public var language: CallLanguage
    public private(set) var lines: [Line]

    public init(started: Date, language: CallLanguage, lines: [Line] = []) {
        self.started = started
        self.language = language
        self.lines = []
        for line in lines { add(line.speaker, line.text, at: line.at) }
    }

    /// Adds a line: trimmed and cut to `maxCharacters`; an empty one, the same words said twice
    /// in a row by the same speaker, and anything past `maxLines` are left out.
    public mutating func add(_ speaker: Speaker, _ text: String, at date: Date) {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxCharacters))
        guard !trimmed.isEmpty, lines.count < Self.maxLines else { return }
        if let last = lines.last, last.speaker == speaker, last.text == trimmed { return }
        lines.append(Line(speaker: speaker, text: trimmed, at: date))
    }

    /// How many lines each side said (what the App Log may say).
    public var counts: (nina: Int, person: Int) {
        (lines.filter { $0.speaker == .nina }.count, lines.filter { $0.speaker == .person }.count)
    }

    public var isEmpty: Bool { lines.isEmpty }

    /// The file's bytes (sorted keys, ISO 8601 dates).
    public var encoded: Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(self)
    }

    /// Read from the file's bytes; nil when they aren't a transcript.
    public init?(data: Data) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode(CallTranscript.self, from: data) else { return nil }
        self.init(started: decoded.started, language: decoded.language, lines: decoded.lines)
    }
}

/// Which voice speaks a check-in.
public enum CallVoiceChoice: Equatable, Sendable {
    /// The device's voice (AVSpeechSynthesizer).
    case device
    /// ElevenLabs with this voice and speech model.
    case elevenLabs(voice: String, model: String)

    /// "Send Nina's sentences to ElevenLabs" (Bool, device-only, off until switched on here).
    public static let consentKey = "nina.call.elevenLabsConsent"

    /// ElevenLabs only when it is picked, its consent is on, a key is saved here and a voice and a
    /// model were picked from the account's lists; the device's voice otherwise.
    public static func choice(_ settings: CallSettings, consented: Bool, hasKey: Bool) -> CallVoiceChoice {
        let voice = settings.voiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = settings.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard settings.usesElevenLabs, consented, hasKey, !voice.isEmpty, !model.isEmpty else { return .device }
        return .elevenLabs(voice: voice, model: model)
    }

    /// What Settings says under the voice ("" when ElevenLabs speaks).
    public static func note(_ settings: CallSettings, consented: Bool, hasKey: Bool) -> String {
        guard settings.usesElevenLabs else { return "" }
        if !hasKey { return "Add your ElevenLabs key below – until then your device's voice speaks." }
        if !consented { return "Switch on \u{201C}Send Nina's sentences to ElevenLabs\u{201D} – until then your device's voice speaks." }
        if settings.voiceID.isEmpty || settings.modelID.isEmpty {
            return "Choose a voice and a speech model – until then your device's voice speaks."
        }
        return ""
    }
}
