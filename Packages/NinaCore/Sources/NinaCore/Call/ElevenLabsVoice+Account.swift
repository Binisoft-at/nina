import Foundation
import BinisoftKitCore

// Round 10: what ElevenLabs says about the account – its voices, its speech models and the
// month's characters – and the voice and model Nina uses when none is picked yet. Ported from
// Hera's SpeechAccount; the model list is new (Nina never names a model id: it picks one the
// account offers for the call's language).
//
// Owner decision (q9): ElevenLabs speaks as soon as it is chosen and allowed – no "Choose" first.
// Once the lists are in, `picks` fills in a voice and a speech model by the rules of `voice(...)`
// and `model(...)`, from what the lists say about each (never a name or an id written here). The
// pickers stay, so the person can change either.

extension ElevenLabsVoice {
    public enum Gender: String, Sendable { case female, male, other }

    /// Where a voice comes from (the answer's `category`).
    public enum Source: String, Sendable {
        /// Added to the account by the person: from the Voice Library or designed there.
        case added
        /// One of ElevenLabs' own voices every account has (`premade`, or no category).
        case standard
        /// A copy of a real person's voice (`cloned`) – often the account holder's own, so Nina
        /// takes it by herself only when the account has no other voice.
        case clone
    }

    public struct Voice: Identifiable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var gender: Gender
        /// "Austrian, warm": what ElevenLabs writes about it.
        public var detail: String
        /// A short sample that costs no characters (https only).
        public var sample: URL?
        public var source: Source
        /// ISO 639-1 codes ElevenLabs lists for it ("de"): its verified languages and its language
        /// label. Empty: not known.
        public var languages: [String]

        public init(id: String, name: String, gender: Gender = .other, detail: String = "", sample: URL? = nil,
                    source: Source = .standard, languages: [String] = []) {
            self.id = id
            self.name = name
            self.gender = gender
            self.detail = detail
            self.sample = sample
            self.source = source
            self.languages = languages
        }

        /// ElevenLabs lists `language` for this voice.
        public func speaks(_ language: CallLanguage) -> Bool { languages.contains(language.rawValue) }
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
        /// ElevenLabs marks it as one of its quick models (`concurrency_group` "turbo"): the
        /// shortest wait before Nina speaks. False when the answer doesn't say.
        public var isLowLatency: Bool

        public init(id: String, name: String = "", canSpeak: Bool = true, languages: [String] = [], canUseStyle: Bool = false,
                    canUseSpeakerBoost: Bool = false, needsAlphaAccess: Bool = false, costFactor: Double = 1,
                    characterLimit: Int = ElevenLabsVoice.defaultCharacterLimit, isLowLatency: Bool = false) {
            self.id = id
            self.name = name.isEmpty ? id : name
            self.canSpeak = canSpeak
            self.languages = languages
            self.canUseStyle = canUseStyle
            self.canUseSpeakerBoost = canUseSpeakerBoost
            self.needsAlphaAccess = needsAlphaAccess
            self.costFactor = costFactor
            self.characterLimit = characterLimit
            self.isLowLatency = isLowLatency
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
            let source: Source = switch item["category"]?.stringValue?.lowercased() ?? "" {
            case "", "premade": .standard
            case "cloned": .clone
            default: .added
            }
            var languages: [String] = []
            let named = (item["verified_languages"]?.arrayValue ?? []).map { $0["language"]?.stringValue } + [labels?["language"]?.stringValue]
            for code in named.compactMap({ $0.flatMap(languageCode) }) where !languages.contains(code) { languages.append(code) }
            return Voice(id: id, name: name, gender: gender, detail: detail.prefix(1).uppercased() + detail.dropFirst(), sample: sample,
                         source: source, languages: languages)
        }.sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
    }

    /// "de", "de-AT", "de_DE", "German" → "de"; nil for what isn't a language.
    static func languageCode(_ text: String) -> String? {
        let word = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch word {
        case "english": return "en"
        case "german", "deutsch": return "de"
        default: break
        }
        let letters = word.prefix(2)
        guard letters.count == 2, letters.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        let rest = word.dropFirst(2)
        guard rest.isEmpty || rest.first == "-" || rest.first == "_" else { return nil }
        return String(letters)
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
                         costFactor: cost.isFinite && cost > 0 ? cost : 1, characterLimit: max(1, min(limit, 100_000)),
                         isLowLatency: item["concurrency_group"]?.stringValue?.lowercased() == "turbo")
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

    /// The voice to use: the one picked as long as it still exists; else Nina's own pick, best
    /// first – a voice ElevenLabs lists for the check-in's `language`, then a female voice (Nina is
    /// "she"), then one the person added to the account (Voice Library, designed) before
    /// ElevenLabs' standard ones; ties keep the list's order (by name). A clone only when the
    /// account has nothing else. nil without voices.
    public static func voice(picked: String?, from voices: [Voice], for language: CallLanguage? = nil) -> Voice? {
        if let picked, let voice = voices.first(where: { $0.id == picked }) { return voice }
        func rank(_ voice: Voice, _ offset: Int) -> (Int, Int, Int, Int, Int) {
            (voice.source == .clone ? 1 : 0, language.map { voice.speaks($0) } == true ? 0 : 1, voice.gender == .female ? 0 : 1,
             voice.source == .added ? 0 : 1, offset)
        }
        return voices.enumerated().min { rank($0.element, $0.offset) < rank($1.element, $1.offset) }?.element
    }

    /// The models that can speak `language` (no alpha-only ones), best for a conversation first:
    /// the ones ElevenLabs marks as quick, then the cheapest (usually also the fastest); ties keep
    /// ElevenLabs' order.
    public static func speechModels(_ models: [Model], for language: CallLanguage) -> [Model] {
        models.enumerated().filter { $0.element.canSpeak && !$0.element.needsAlphaAccess && $0.element.speaks(language) }
            .sorted { ($0.element.isLowLatency ? 0 : 1, $0.element.costFactor, $0.offset)
                < ($1.element.isLowLatency ? 0 : 1, $1.element.costFactor, $1.offset) }
            .map(\.element)
    }

    /// The model to use: the one picked as long as it still speaks `language`, else the first of
    /// `speechModels`.
    public static func model(picked: String?, from models: [Model], for language: CallLanguage) -> Model? {
        let fitting = speechModels(models, for: language)
        if let picked, let model = fitting.first(where: { $0.id == picked }) { return model }
        return fitting.first
    }

    /// The voice and speech model Nina uses with the account's lists: the ones picked before while
    /// they still fit (the model must speak `language`), else her own (`voice(picked:from:for:)`,
    /// `model(picked:from:for:)`). Settings stores them as soon as the lists are in.
    public struct Picks: Equatable, Sendable {
        public var voiceID: String
        public var modelID: String
        /// Why ElevenLabs can't speak with these lists – no voice, or no speech model for the
        /// language; nil when both are there. The device's voice speaks until then.
        public var problem: Problem?

        public init(voiceID: String, modelID: String, problem: Problem? = nil) {
            self.voiceID = voiceID
            self.modelID = modelID
            self.problem = problem
        }
    }

    /// `modelsReadable` false: the key may not read the model list (no "Models" permission) –
    /// the account's default model speaks (`accountDefaultModel`), and only a missing voice is a problem.
    public static func picks(voiceID: String, modelID: String, voices: [Voice], models: [Model], language: CallLanguage,
                             modelsReadable: Bool = true) -> Picks {
        func picked(_ id: String) -> String? {
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        let voice = self.voice(picked: picked(voiceID), from: voices, for: language)
        guard modelsReadable else {
            return Picks(voiceID: voice?.id ?? "", modelID: accountDefaultModel, problem: voice == nil ? .noVoice : nil)
        }
        let model = self.model(picked: picked(modelID), from: models, for: language)
        let problem: Problem? = voice == nil ? .noVoice : (model == nil ? .noModel : nil)
        return Picks(voiceID: voice?.id ?? "", modelID: model?.id ?? "", problem: problem)
    }

    /// Enough characters left for `characters` more (unknown allowance: yes).
    public static func fits(_ characters: Int, in allowance: Allowance?) -> Bool {
        allowance.map { characters <= $0.left } ?? true
    }
}
