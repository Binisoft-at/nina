import Foundation
import BinisoftKitCore

// Round 10: what ElevenLabs says about the account – its voices, its speech models and the
// month's characters – and the voice and model Nina uses when none is picked yet. Ported from
// Hera's SpeechAccount; the model list is new (Nina never names a model id: it picks one the
// account offers for the call's language).

extension ElevenLabsVoice {
    public enum Gender: String, Sendable { case female, male, other }

    public struct Voice: Identifiable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var gender: Gender
        /// "Austrian, warm": what ElevenLabs writes about it.
        public var detail: String
        /// A short sample that costs no characters (https only).
        public var sample: URL?

        public init(id: String, name: String, gender: Gender = .other, detail: String = "", sample: URL? = nil) {
            self.id = id
            self.name = name
            self.gender = gender
            self.detail = detail
            self.sample = sample
        }
    }

    public struct Model: Identifiable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var canSpeak: Bool
        /// ISO 639-1 codes ("en", "de").
        public var languages: [String]
        public var canUseStyle: Bool
        public var canUseSpeakerBoost: Bool
        public var needsAlphaAccess: Bool
        /// ElevenLabs' cost factor (lower is cheaper and usually faster); 1 when unknown.
        public var costFactor: Double
        public var characterLimit: Int

        public init(id: String, name: String = "", canSpeak: Bool = true, languages: [String] = [], canUseStyle: Bool = false,
                    canUseSpeakerBoost: Bool = false, needsAlphaAccess: Bool = false, costFactor: Double = 1,
                    characterLimit: Int = ElevenLabsVoice.defaultCharacterLimit) {
            self.id = id
            self.name = name.isEmpty ? id : name
            self.canSpeak = canSpeak
            self.languages = languages
            self.canUseStyle = canUseStyle
            self.canUseSpeakerBoost = canUseSpeakerBoost
            self.needsAlphaAccess = needsAlphaAccess
            self.costFactor = costFactor
            self.characterLimit = characterLimit
        }

        /// Speaks `language` (a model that lists no languages is taken to speak English only).
        public func speaks(_ language: CallLanguage) -> Bool {
            languages.isEmpty ? language == .english : languages.contains(language.rawValue)
        }
    }

    public struct Allowance: Equatable, Sendable {
        public var used: Int
        public var limit: Int
        public var renews: Date?

        public init(used: Int, limit: Int, renews: Date? = nil) {
            self.used = used
            self.limit = limit
            self.renews = renews
        }

        public var left: Int { max(0, limit - used) }
        public var share: Double { limit > 0 ? min(1, Double(used) / Double(limit)) : 0 }
    }

    // MARK: Reading answers

    /// From the answer to `voicesRequest`; nil when it isn't readable. Sorted by name.
    public static func voices(_ data: Data) -> [Voice]? {
        guard let answer = try? AIJSON.parse(data), let list = answer["voices"]?.arrayValue else { return nil }
        return list.compactMap { item -> Voice? in
            guard let id = item["voice_id"]?.stringValue, isSafeID(id), let name = item["name"]?.stringValue else { return nil }
            let labels = item["labels"]
            let gender: Gender = switch labels?["gender"]?.stringValue?.lowercased() {
            case "female": .female
            case "male": .male
            default: .other
            }
            let words = [labels?["accent"]?.stringValue, labels?["description"]?.stringValue ?? labels?["descriptive"]?.stringValue]
                .compactMap { $0 }.filter { !$0.isEmpty }
            let detail = words.joined(separator: ", ").replacingOccurrences(of: "_", with: " ")
            let sample = item["preview_url"]?.stringValue.flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" ? $0 : nil }
            return Voice(id: id, name: name, gender: gender, detail: detail.prefix(1).uppercased() + detail.dropFirst(), sample: sample)
        }.sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
    }

    /// From the answer to `modelsRequest` (a list); nil when it isn't readable. In the answer's order.
    public static func models(_ data: Data) -> [Model]? {
        guard let answer = try? AIJSON.parse(data), let list = answer.arrayValue ?? answer["models"]?.arrayValue else { return nil }
        return list.compactMap { item -> Model? in
            guard let id = item["model_id"]?.stringValue, !id.isEmpty, id.count <= 64,
                  id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == ".") }) else { return nil }
            let languages = (item["languages"]?.arrayValue ?? []).compactMap { $0["language_id"]?.stringValue?.lowercased() }
                .map { String($0.prefix(2)) }
            let cost = item["token_cost_factor"]?.doubleValue ?? item["model_rates"]?["character_cost_multiplier"]?.doubleValue ?? 1
            let limit = item["maximum_text_length_per_request"]?.intValue ?? defaultCharacterLimit
            return Model(id: id, name: item["name"]?.stringValue ?? id, canSpeak: item["can_do_text_to_speech"]?.boolValue ?? false,
                         languages: languages, canUseStyle: item["can_use_style"]?.boolValue ?? false,
                         canUseSpeakerBoost: item["can_use_speaker_boost"]?.boolValue ?? false,
                         needsAlphaAccess: item["requires_alpha_access"]?.boolValue ?? false,
                         costFactor: cost.isFinite && cost > 0 ? cost : 1, characterLimit: max(1, min(limit, 100_000)))
        }
    }

    /// From the answer to `subscriptionRequest`.
    public static func allowance(_ data: Data) -> Allowance? {
        guard let answer = try? AIJSON.parse(data), let used = answer["character_count"]?.doubleValue,
              let limit = answer["character_limit"]?.doubleValue, used.isFinite, limit.isFinite, abs(used) < 1e12,
              abs(limit) < 1e12 else { return nil }
        return Allowance(used: Int(used), limit: Int(limit),
                         renews: answer["next_character_count_reset_unix"]?.doubleValue.map { Date(timeIntervalSince1970: $0) })
    }

    // MARK: Picking

    /// The voice to use: the one picked as long as it still exists, else the first female voice,
    /// else the first voice; nil without voices.
    public static func voice(picked: String?, from voices: [Voice]) -> Voice? {
        if let picked, let voice = voices.first(where: { $0.id == picked }) { return voice }
        return voices.first { $0.gender == .female } ?? voices.first
    }

    /// The models that can speak `language` (no alpha-only ones), cheapest (and usually fastest –
    /// a check-in is a conversation) first; ties keep ElevenLabs' order.
    public static func speechModels(_ models: [Model], for language: CallLanguage) -> [Model] {
        models.enumerated().filter { $0.element.canSpeak && !$0.element.needsAlphaAccess && $0.element.speaks(language) }
            .sorted { ($0.element.costFactor, $0.offset) < ($1.element.costFactor, $1.offset) }
            .map(\.element)
    }

    /// The model to use: the one picked as long as it still speaks `language`, else the first of
    /// `speechModels`.
    public static func model(picked: String?, from models: [Model], for language: CallLanguage) -> Model? {
        let fitting = speechModels(models, for: language)
        if let picked, let model = fitting.first(where: { $0.id == picked }) { return model }
        return fitting.first
    }

    /// Enough characters left for `characters` more (unknown allowance: yes).
    public static func fits(_ characters: Int, in allowance: Allowance?) -> Bool {
        allowance.map { characters <= $0.left } ?? true
    }
}
