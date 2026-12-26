import Foundation

// Round 10, the check-in in the app (package C2): the last check-in's words, and which voice
// speaks.
//
// - The transcript is kept on this device only, for the last check-in alone (a new one replaces
//   it): a file in Application Support, left out of device backups. The App Log never gets its
//   text – only counts.
// - ElevenLabs speaks only when it is chosen as Nina's voice AND its own consent was given AND a
//   key is saved AND the account's lists gave a voice and a speech model. Choosing it asks for the
//   consent in the same step (owner decision q9: one step, Hera's key taken over); the consent is
//   stored on its own, with its version, so choosing ElevenLabs again later asks once more when
//   what is sent changed. A key that another Binisoft app saved is no consent to send Nina's
//   sentences there.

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

    /// The consent to send Nina's sentences to ElevenLabs (device-only, never synced): the
    /// `consentVersion` agreed to, an Int. 1.9.0's switch stored `true` – that was version 1.
    /// Choosing this device's voice leaves it as it is; only `Allow` writes it.
    public static let consentKey = "nina.call.elevenLabsConsent"

    /// The version of what Nina asks before anything goes to ElevenLabs. Raise it when what is
    /// sent changes: an older yes then counts as no, and choosing ElevenLabs asks again.
    /// 2 (round 11): Ask Nina's spoken answers go there too, not only the check-in's sentences.
    public static let consentVersion = 2

    /// The version a stored consent value agreed to (0: none).
    public static func consentedVersion(_ stored: Any?) -> Int {
        if let version = stored as? Int { return max(0, version) }
        if let on = stored as? Bool { return on ? 1 : 0 }
        if let version = stored as? Double, version.isFinite, abs(version) < 1e6 { return max(0, Int(version)) }
        return 0
    }

    /// The stored consent covers what is sent now.
    public static func isConsented(_ stored: Any?) -> Bool {
        consentedVersion(stored) >= consentVersion
    }

    /// Asked when ElevenLabs is chosen (and by "Allow Sending to ElevenLabs" when an older yes
    /// doesn't count any more). Nothing is sent before Allow.
    public static let consentTitle = "Send Nina's sentences to ElevenLabs?"

    public static func consentMessage(hasKey: Bool) -> String {
        var text = "ElevenLabs then speaks for Nina: it gets the sentences she says out loud – in a check-in and when you "
            + "talk with her in Ask Nina – with the meal names, foods and kcal she reads back. Never your voice, Apple "
            + "Health values or photos."
        text += hasKey
            ? " Nina uses the ElevenLabs key that's already saved – the one your Binisoft apps share."
            : " Then paste your ElevenLabs key."
        return text
    }

    public static let consentAllow = "Allow"

    /// ElevenLabs only when it is chosen, its consent is given, a key is saved here and a voice
    /// and a model came from the account's lists; the device's voice otherwise.
    public static func choice(_ settings: CallSettings, consented: Bool, hasKey: Bool) -> CallVoiceChoice {
        let voice = settings.voiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = settings.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard settings.usesElevenLabs, consented, hasKey, !voice.isEmpty, !model.isEmpty else { return .device }
        return .elevenLabs(voice: voice, model: model)
    }

    /// What Settings says under the voice ("" when ElevenLabs speaks).
    public static func note(_ settings: CallSettings, consented: Bool, hasKey: Bool) -> String {
        guard settings.usesElevenLabs else { return "" }
        if !consented { return "Allow sending Nina's sentences to ElevenLabs below – until then your device's voice speaks." }
        if !hasKey { return "Add your ElevenLabs key below – until then your device's voice speaks." }
        if settings.voiceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || settings.modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Nina picks a voice and a speech model from your ElevenLabs account as soon as it answers – until then your device's voice speaks."
        }
        return ""
    }
}
