import Foundation
import BinisoftKitCore

// Round 10 ("Nina calls you"): Nina's voice from ElevenLabs, ported from Hera's tested request
// builder (HeraPrograms/AudioGuide.swift, HeraCore/Display/SpeechAccount.swift). Off until chosen
// and allowed in Settings → Check-ins with Nina (one step: Voice → ElevenLabs asks once,
// `CallVoiceChoice.consentMessage`); without it, or when it fails, the device's own voice speaks.
//
// The key is the one Maria and Hera already use: a generic password in the shared Keychain group,
// service `at.binisoft.shared`, account `elevenlabs.apiKey`. The app reads it with
// kSecUseDataProtectionKeychain, kSecAttrSynchronizable = any and kSecAttrAccessGroup = the
// Info.plist value `BinisoftSharedKeychainGroup` (App/Sources/Services/ElevenLabsKeychain.swift).
// Deleting it removes it for every Binisoft app.
//
// No voice or model id is written into the repo: both come from the account's own lists
// (`v1/voices`, `v1/models`). Only fields every speech model takes are sent (text, model, the voice
// settings the model says it can use) – no language code, speed or neighbouring text, which some
// models refuse. What is sent is Nina's own sentence: never the person's voice, never Health values
// or photos.

/// Requests to ElevenLabs and what its answers mean.
public enum ElevenLabsVoice {
    /// The shared Keychain item.
    public static let keychainService = "at.binisoft.shared"
    public static let keychainAccount = "elevenlabs.apiKey"
    public static let host = "api.elevenlabs.io"
    /// 44.1 kHz, 128 kbit/s.
    public static let format = "mp3_44100_128"
    /// A shorter answer is no audio but an error text.
    public static let smallestAudio = 512
    /// Stands for "the account's default speech model" when the key may not read the model list
    /// (no "Models" permission): the request then names no model and ElevenLabs uses its default.
    /// Not a model id – it is never sent.
    public static let accountDefaultModel = "account-default"
    /// Characters of one request when the model says nothing (a check-in line is far shorter).
    public static let defaultCharacterLimit = 2_500
    /// Seconds one request may take before the device's voice says the line instead.
    public static let timeout: Double = 12

    /// Voice settings for Nina: warm and steady, a little expressive.
    public struct Settings: Equatable, Hashable, Sendable {
        public var stability: Double
        public var similarity: Double
        public var style: Double
        public var speakerBoost: Bool

        public init(stability: Double = 0.5, similarity: Double = 0.8, style: Double = 0.1, speakerBoost: Bool = true) {
            self.stability = stability
            self.similarity = similarity
            self.style = style
            self.speakerBoost = speakerBoost
        }

        public static let nina = Settings()
    }

    // MARK: Requests

    /// One sentence to speak.
    public struct Speech: Equatable, Hashable, Sendable {
        public var text: String
        public var voice: String
        public var model: Model
        public var settings: Settings

        public init(text: String, voice: String, model: Model, settings: Settings = .nina) {
            self.text = text
            self.voice = voice
            self.model = model
            self.settings = settings
        }

        /// The audio file's name: it depends on everything that changes the sound and nothing
        /// else, so the same sentence is never fetched twice ("Done – it's in your diary.").
        public var cacheKey: String {
            let numbers = [settings.stability, settings.similarity, model.canUseStyle ? settings.style : 0]
                .map { String(format: "%.3f", $0) }.joined(separator: ",")
            let parts = ["nina.speech.1", text, voice, model.id, numbers, model.canUseSpeakerBoost && settings.speakerBoost ? "boost" : "",
                         format]
            return ExchangeHash.hex(parts.joined(separator: "\u{1F}"))
        }

        public var fileName: String { cacheKey + ".mp3" }

        /// Characters ElevenLabs counts.
        public var characters: Int { text.count }

        /// The body, keys sorted (the same bytes for the same sentence).
        public var body: AIJSON {
            var voiceSettings: [String: AIJSON] = [
                "stability": .number(settings.stability),
                "similarity_boost": .number(settings.similarity),
            ]
            if model.canUseStyle { voiceSettings["style"] = .number(settings.style) }
            if model.canUseSpeakerBoost { voiceSettings["use_speaker_boost"] = .bool(settings.speakerBoost) }
            var members: [String: AIJSON] = ["text": .string(text), "voice_settings": .object(voiceSettings)]
            if model.id != ElevenLabsVoice.accountDefaultModel { members["model_id"] = .string(model.id) }
            return .object(members)
        }

        /// nil when the key is empty, the voice id can't be part of an address, or the text is empty
        /// or longer than the model takes.
        public func request(apiKey: String) -> AIHTTPRequest? {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= model.characterLimit, ElevenLabsVoice.isSafeID(voice),
                  !model.id.isEmpty else { return nil }
            return ElevenLabsVoice.request("POST", "v1/text-to-speech/\(voice)?output_format=\(format)", apiKey: apiKey,
                                           body: Data(body.jsonString.utf8), accept: "audio/mpeg")
        }
    }

    /// The account's voices.
    public static func voicesRequest(apiKey: String) -> AIHTTPRequest? { request("GET", "v1/voices", apiKey: apiKey) }
    /// The speech models.
    public static func modelsRequest(apiKey: String) -> AIHTTPRequest? { request("GET", "v1/models", apiKey: apiKey) }
    /// Used and allowed characters of the month.
    public static func subscriptionRequest(apiKey: String) -> AIHTTPRequest? { request("GET", "v1/user/subscription", apiKey: apiKey) }

    static func request(_ method: String, _ path: String, apiKey: String, body: Data? = nil,
                        accept: String = "application/json") -> AIHTTPRequest? {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.contains(where: { $0.isNewline }), let url = URL(string: "https://\(host)/" + path) else { return nil }
        var headers = ["xi-api-key": key, "accept": accept]
        if body != nil { headers["content-type"] = "application/json" }
        return AIHTTPRequest(method: method, url: url, headers: headers, body: body)
    }

    /// Letters and digits only.
    static func isSafeID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    /// A long line in parts of at most `limit` characters, cut at sentence ends (else at spaces).
    public static func pieces(_ text: String, limit: Int) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard limit > 0, trimmed.count > limit else { return trimmed.isEmpty ? [] : [trimmed] }
        var result: [String] = []
        var current = ""
        func flush() {
            let piece = current.trimmingCharacters(in: .whitespaces)
            if !piece.isEmpty { result.append(piece) }
            current = ""
        }
        var sentence = ""
        var sentences: [String] = []
        for character in trimmed {
            sentence.append(character)
            if ".!?".contains(character) {
                sentences.append(sentence)
                sentence = ""
            }
        }
        if !sentence.isEmpty { sentences.append(sentence) }
        for part in sentences {
            if current.count + part.count > limit { flush() }
            if part.count > limit {
                for word in part.split(separator: " ") {
                    if current.count + word.count + 1 > limit { flush() }
                    current += (current.isEmpty ? "" : " ") + word.prefix(limit)
                }
            } else {
                current += part
            }
        }
        flush()
        return result
    }

    // MARK: Problems

    /// What can go wrong, in words that say what to do. The device's voice always steps in.
    public enum Problem: Error, Equatable, Sendable {
        case noKey, wrongKey, usedUp, voiceNotAllowed, voiceMissing, noVoice, noModel, busy, offline
        /// The key works but lacks a permission: ElevenLabs' name for it ("voices_read",
        /// "text_to_speech"; "" when the answer doesn't say).
        case missingPermission(String)
        case timedOut, noAudio, tooLong
        case other(Int)

        /// What an answer means; nil = it worked. `audio`: the answer should be sound.
        public static func from(status: Int, body: Data, audio: Bool = false) -> Problem? {
            let text = String(decoding: body.prefix(2_000), as: UTF8.self).lowercased()
            if (200..<300).contains(status) {
                return audio && body.count < smallestAudio ? .noAudio : nil
            }
            if text.contains("quota_exceeded") { return .usedUp }
            if text.contains("missing_permissions") { return .missingPermission(permission(in: text)) }
            switch status {
            case 401: return .wrongKey
            case 402, 403: return .voiceNotAllowed
            case 404: return .voiceMissing
            case 408, 429, 500...599: return .busy
            default: return text.contains("voice_not_found") ? .voiceMissing : .other(status)
            }
        }

        public var text: String {
            switch self {
            case .noKey: "There is no ElevenLabs key on this device yet."
            case .wrongKey: "ElevenLabs doesn't accept this key. Copy it once more, or create a new one."
            case .missingPermission(let permission):
                Self.permissionText(permission)
            case .usedUp: "Your ElevenLabs characters for this month are used up. Your device's voice speaks until they renew."
            case .voiceNotAllowed: "This voice isn't part of your ElevenLabs plan. Choose another one."
            case .voiceMissing: "ElevenLabs doesn't know this voice any more. Choose another one."
            case .noVoice: "Your ElevenLabs account has no voice yet. Add one at ElevenLabs."
            case .noModel: "ElevenLabs offers no speech model for this language on your account."
            case .busy: "ElevenLabs is busy right now. Your device's voice speaks for now."
            case .offline: "No connection to ElevenLabs. Your device's voice speaks for now."
            case .timedOut: "ElevenLabs took too long. Your device's voice speaks for now."
            case .noAudio: "ElevenLabs sent no sound. Your device's voice speaks for now."
            case .tooLong: "That sentence is too long for ElevenLabs. Your device's voice says it."
            case .other(let code): "ElevenLabs couldn't do this (error \(code))."
            }
        }

        /// The permissions Nina needs, as ElevenLabs names them in an answer, in the order they're asked.
        public static let knownPermissions = ["text_to_speech", "voices_read", "models_read", "user_read"]

        /// Which permission an answer says is missing ("" when it names none Nina knows).
        static func permission(in text: String) -> String {
            if let known = knownPermissions.first(where: { text.contains($0) }) { return known }
            guard let range = text.range(of: #"permission[s]?\s+([a-z_]+)"#, options: .regularExpression) else { return "" }
            let word = text[range].split(separator: " ").last.map(String.init) ?? ""
            return word.contains("_") ? word : ""
        }

        /// What to switch on at ElevenLabs for `permission` – named the way ElevenLabs' key page
        /// shows it. Making a new key without restrictions always works too.
        public static func permissionText(_ permission: String) -> String {
            let fix = " At ElevenLabs, open the key under Developers \u{2192} API Keys and allow it, or make a new key "
                + "without restrictions and paste it here."
            switch permission {
            case "voices_read":
                return "This ElevenLabs key may not read your voices (\u{201C}Voices\u{201D}: Read)." + fix
            case "text_to_speech":
                return "This ElevenLabs key may not speak (\u{201C}Text to Speech\u{201D})." + fix
            case "models_read":
                return "This ElevenLabs key may not read the speech models (\u{201C}Models\u{201D}: Read)." + fix
            case "user_read":
                return "This ElevenLabs key may not read your account (\u{201C}User\u{201D}: Read)." + fix
            default:
                return "The key works, but it isn't allowed to do this. Nina needs \u{201C}Text to Speech\u{201D} and "
                    + "\u{201C}Voices\u{201D} (Read)." + fix
            }
        }

        /// The rest of the check-in would fail the same way: the device's voice takes over for good.
        public var stopsEverything: Bool {
            switch self {
            case .busy, .timedOut, .noAudio, .offline, .tooLong, .other: false
            default: true
            }
        }
    }

    // MARK: What is sent (Settings → Nina's voice)

    /// What goes to ElevenLabs.
    public static let sent: [String] = [
        "The sentences Nina says out loud – in a check-in and when you talk with her in Ask Nina – with the meal names, foods and kcal she reads back",
        "The voice and speech model Nina uses (from your account; you can change them)",
    ]

    /// What never goes to ElevenLabs.
    public static let notSent: [String] = [
        "Your voice – what you say becomes text on this device and goes only to the AI",
        "Apple Health values",
        "Photos",
    ]
}
