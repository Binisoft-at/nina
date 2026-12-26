import BinisoftKitCore
import Foundation
import Testing
@testable import NinaCore

/// Round 10: Nina's voice from ElevenLabs – the requests (ported from Hera), the account's voices,
/// models and characters, the voice and model Nina picks when none is picked, what each failure
/// means, and the cache key. Every id, name and number here is made up.
@Suite("ElevenLabs voice")
struct ElevenLabsVoiceTests {
    let model = ElevenLabsVoice.Model(id: "model_fast_x", name: "Fast", languages: ["en", "de"], canUseStyle: true,
                                      canUseSpeakerBoost: true, costFactor: 0.5)
    let plain = ElevenLabsVoice.Model(id: "model_plain_y", name: "Plain", languages: ["en", "de"], costFactor: 1)

    // MARK: Requests

    @Test func theSpeechRequest() throws {
        let speech = ElevenLabsVoice.Speech(text: "Done, it's in your diary.", voice: "VoiceAbc123", model: model)
        let request = try #require(speech.request(apiKey: " test-key \n"))
        #expect(request.method == "POST")
        #expect(request.url.absoluteString == "https://api.elevenlabs.io/v1/text-to-speech/VoiceAbc123?output_format=mp3_44100_128")
        #expect(request.headers == ["xi-api-key": "test-key", "accept": "audio/mpeg", "content-type": "application/json"])
        let body = try #require(request.body.map { String(decoding: $0, as: UTF8.self) })
        #expect(body == #"{"model_id":"model_fast_x","text":"Done, it's in your diary.","voice_settings":{"similarity_boost":0.8,"stability":0.5,"style":0.1,"use_speaker_boost":true}}"#)
        // Only what every model takes: no language code, speed or neighbouring text.
        #expect(!body.contains("language_code") && !body.contains("speed") && !body.contains("previous_text"))
        // A model without style or speaker boost gets neither.
        let simple = ElevenLabsVoice.Speech(text: "Hi", voice: "VoiceAbc123", model: plain).body.jsonString
        #expect(simple == #"{"model_id":"model_plain_y","text":"Hi","voice_settings":{"similarity_boost":0.8,"stability":0.5}}"#)
    }

    @Test func badInputGivesNoRequest() {
        #expect(ElevenLabsVoice.Speech(text: "Hi", voice: "../voices", model: model).request(apiKey: "k") == nil)
        #expect(ElevenLabsVoice.Speech(text: "Hi", voice: "", model: model).request(apiKey: "k") == nil)
        #expect(ElevenLabsVoice.Speech(text: "  ", voice: "VoiceAbc123", model: model).request(apiKey: "k") == nil)
        #expect(ElevenLabsVoice.Speech(text: "Hi", voice: "VoiceAbc123", model: model).request(apiKey: "") == nil)
        #expect(ElevenLabsVoice.Speech(text: "Hi", voice: "VoiceAbc123", model: model).request(apiKey: "a\nb") == nil)
        var short = model
        short.characterLimit = 5
        #expect(ElevenLabsVoice.Speech(text: "Longer than five", voice: "VoiceAbc123", model: short).request(apiKey: "k") == nil)
    }

    @Test func theAccountRequests() throws {
        let voices = try #require(ElevenLabsVoice.voicesRequest(apiKey: "k"))
        #expect(voices.method == "GET" && voices.url.absoluteString == "https://api.elevenlabs.io/v1/voices")
        #expect(voices.headers == ["xi-api-key": "k", "accept": "application/json"])
        #expect(voices.body == nil)
        #expect(ElevenLabsVoice.modelsRequest(apiKey: "k")?.url.absoluteString == "https://api.elevenlabs.io/v1/models")
        #expect(ElevenLabsVoice.subscriptionRequest(apiKey: "k")?.url.absoluteString == "https://api.elevenlabs.io/v1/user/subscription")
        #expect(ElevenLabsVoice.keychainService == "at.binisoft.shared")
        #expect(ElevenLabsVoice.keychainAccount == "elevenlabs.apiKey")
    }

    @Test func theCacheKeyDependsOnTheSoundOnly() {
        let one = ElevenLabsVoice.Speech(text: "Anything else?", voice: "VoiceAbc123", model: model)
        #expect(one.cacheKey == ElevenLabsVoice.Speech(text: "Anything else?", voice: "VoiceAbc123", model: model).cacheKey)
        #expect(one.cacheKey.count == 16)
        #expect(one.fileName == one.cacheKey + ".mp3")
        #expect(one.cacheKey != ElevenLabsVoice.Speech(text: "Anything else? ", voice: "VoiceAbc123", model: model).cacheKey)
        #expect(one.cacheKey != ElevenLabsVoice.Speech(text: "Anything else?", voice: "VoiceDef456", model: model).cacheKey)
        #expect(one.cacheKey != ElevenLabsVoice.Speech(text: "Anything else?", voice: "VoiceAbc123", model: plain).cacheKey)
        var calmer = ElevenLabsVoice.Settings.nina
        calmer.stability = 0.7
        #expect(one.cacheKey != ElevenLabsVoice.Speech(text: "Anything else?", voice: "VoiceAbc123", model: model, settings: calmer).cacheKey)
        // A setting the model doesn't use changes nothing.
        var styled = ElevenLabsVoice.Settings.nina
        styled.style = 0.9
        #expect(ElevenLabsVoice.Speech(text: "Hi", voice: "VoiceAbc123", model: plain).cacheKey
            == ElevenLabsVoice.Speech(text: "Hi", voice: "VoiceAbc123", model: plain, settings: styled).cacheKey)
    }

    @Test func longLinesComeInPieces() {
        let text = "One sentence here. Another one there! And a third?"
        #expect(ElevenLabsVoice.pieces(text, limit: 100) == [text])
        #expect(ElevenLabsVoice.pieces(text, limit: 20) == ["One sentence here.", "Another one there!", "And a third?"])
        #expect(ElevenLabsVoice.pieces("word word word word", limit: 9) == ["word word", "word word"])
        #expect(ElevenLabsVoice.pieces("   ", limit: 10).isEmpty)
        #expect(ElevenLabsVoice.pieces(text, limit: 20).allSatisfy { $0.count <= 20 })
    }

    // MARK: The account

    @Test func voicesFromTheAccount() throws {
        let json = #"""
        {"voices":[
          {"voice_id":"VoiceZed9","name":"Zoe","labels":{"gender":"female","accent":"austrian","description":"warm_calm"},"preview_url":"https://example.com/z.mp3"},
          {"voice_id":"VoiceAnn1","name":"anna","labels":{"gender":"male"},"preview_url":"http://example.com/a.mp3"},
          {"voice_id":"../bad","name":"Bad"},
          {"name":"No id"}
        ]}
        """#
        let voices = try #require(ElevenLabsVoice.voices(Data(json.utf8)))
        #expect(voices.map(\.id) == ["VoiceAnn1", "VoiceZed9"])
        #expect(voices[1].gender == .female)
        #expect(voices[1].detail == "Austrian, warm calm")
        #expect(voices[1].sample?.absoluteString == "https://example.com/z.mp3")
        #expect(voices[0].sample == nil)
        #expect(ElevenLabsVoice.voices(Data("nope".utf8)) == nil)
        // Picked voice kept while it exists; else the first female voice; else the first.
        #expect(ElevenLabsVoice.voice(picked: "VoiceAnn1", from: voices)?.id == "VoiceAnn1")
        #expect(ElevenLabsVoice.voice(picked: "Gone", from: voices)?.id == "VoiceZed9")
        #expect(ElevenLabsVoice.voice(picked: nil, from: [voices[0]])?.id == "VoiceAnn1")
        #expect(ElevenLabsVoice.voice(picked: nil, from: []) == nil)
    }

    @Test func whereAVoiceComesFromAndWhatItSpeaks() throws {
        let json = #"""
        {"voices":[
          {"voice_id":"VoiceStd1","name":"Ada","category":"premade","labels":{"gender":"female","language":"en"}},
          {"voice_id":"VoiceLib2","name":"Bea","category":"professional","labels":{"gender":"female"},
           "verified_languages":[{"language":"de","locale":"de-AT"},{"language":"en"},{"language":"DE"}]},
          {"voice_id":"VoiceOwn3","name":"Cleo","category":"cloned","labels":{"gender":"female","language":"German"}},
          {"voice_id":"VoiceGen4","name":"Dan","category":"generated","labels":{"gender":"male","language":"de_DE"}},
          {"voice_id":"VoiceOld5","name":"Eve","labels":{"language":"not a language"}}
        ]}
        """#
        let voices = try #require(ElevenLabsVoice.voices(Data(json.utf8)))
        #expect(voices.map(\.source) == [.standard, .added, .clone, .added, .standard])
        #expect(voices.map(\.languages) == [["en"], ["de", "en"], ["de"], ["de"], []])
        #expect(voices[1].speaks(.german) && !voices[0].speaks(.german) && !voices[4].speaks(.english))
        #expect(ElevenLabsVoice.languageCode("de-AT") == "de")
        #expect(ElevenLabsVoice.languageCode("English") == "en")
        #expect(ElevenLabsVoice.languageCode("deu") == nil)
        #expect(ElevenLabsVoice.languageCode("") == nil)
    }

    @Test func ninaPicksAVoiceByHerself() {
        let english = ElevenLabsVoice.Voice(id: "VoiceStd1", name: "Ada", gender: .female, languages: ["en"])
        let library = ElevenLabsVoice.Voice(id: "VoiceLib2", name: "Bea", gender: .female, source: .added, languages: ["de", "en"])
        let clone = ElevenLabsVoice.Voice(id: "VoiceOwn3", name: "Cleo", gender: .female, source: .clone, languages: ["de"])
        let male = ElevenLabsVoice.Voice(id: "VoiceGen4", name: "Dan", gender: .male, source: .added, languages: ["de"])
        let standard = ElevenLabsVoice.Voice(id: "VoiceStd5", name: "Eva", gender: .female, languages: ["de"])
        let all = [english, library, clone, male, standard]
        // German: a female voice for German, one the person added before ElevenLabs' own.
        #expect(ElevenLabsVoice.voice(picked: nil, from: all, for: .german)?.id == "VoiceLib2")
        #expect(ElevenLabsVoice.voice(picked: nil, from: [english, clone, male, standard], for: .german)?.id == "VoiceStd5")
        // The language comes before Nina being "she"; a clone (often the person's own voice) only
        // when nothing else is there.
        #expect(ElevenLabsVoice.voice(picked: nil, from: [english, clone, male], for: .german)?.id == "VoiceGen4")
        #expect(ElevenLabsVoice.voice(picked: nil, from: [english, clone], for: .german)?.id == "VoiceStd1")
        #expect(ElevenLabsVoice.voice(picked: nil, from: [clone], for: .german)?.id == "VoiceOwn3")
        // English: the voices listed for English, then the same order.
        #expect(ElevenLabsVoice.voice(picked: nil, from: [english, library], for: .english)?.id == "VoiceLib2")
        #expect(ElevenLabsVoice.voice(picked: nil, from: [english, standard], for: .english)?.id == "VoiceStd1")
        // Nothing known about any of them: the first female voice, then the first.
        let plainA = ElevenLabsVoice.Voice(id: "VoiceA", name: "A")
        let plainB = ElevenLabsVoice.Voice(id: "VoiceB", name: "B", gender: .female)
        #expect(ElevenLabsVoice.voice(picked: nil, from: [plainA, plainB], for: .german)?.id == "VoiceB")
        #expect(ElevenLabsVoice.voice(picked: nil, from: [plainA], for: .german)?.id == "VoiceA")
        // A voice the person picked stays, whatever it is.
        #expect(ElevenLabsVoice.voice(picked: "VoiceOwn3", from: all, for: .german)?.id == "VoiceOwn3")
    }

    @Test func picksFillInWhatIsMissing() {
        let voices = [ElevenLabsVoice.Voice(id: "VoiceStd1", name: "Ada", gender: .female, languages: ["de"]),
                      ElevenLabsVoice.Voice(id: "VoiceStd2", name: "Bob", gender: .male, languages: ["de"])]
        let models = [ElevenLabsVoice.Model(id: "model_rich_a", languages: ["en", "de"], costFactor: 1),
                      ElevenLabsVoice.Model(id: "model_quick_b", languages: ["en", "de"], costFactor: 1, isLowLatency: true),
                      ElevenLabsVoice.Model(id: "model_en_c", languages: ["en"], costFactor: 0.5)]
        // Nothing picked yet ("Choose" is never needed): Nina's own picks.
        #expect(ElevenLabsVoice.picks(voiceID: "", modelID: " ", voices: voices, models: models, language: .german)
            == .init(voiceID: "VoiceStd1", modelID: "model_quick_b"))
        // What the person picked stays while it fits.
        #expect(ElevenLabsVoice.picks(voiceID: "VoiceStd2", modelID: "model_rich_a", voices: voices, models: models, language: .german)
            == .init(voiceID: "VoiceStd2", modelID: "model_rich_a"))
        // An English-only model doesn't speak a German check-in; a voice that's gone is replaced.
        #expect(ElevenLabsVoice.picks(voiceID: "VoiceGone", modelID: "model_en_c", voices: voices, models: models, language: .german)
            == .init(voiceID: "VoiceStd1", modelID: "model_quick_b"))
        // Nothing fits: say why (the device's voice speaks).
        let noModel = ElevenLabsVoice.picks(voiceID: "", modelID: "", voices: voices, models: [models[2]], language: .german)
        #expect(noModel == .init(voiceID: "VoiceStd1", modelID: "", problem: .noModel))
        let noVoice = ElevenLabsVoice.picks(voiceID: "VoiceStd1", modelID: "", voices: [], models: models, language: .german)
        #expect(noVoice == .init(voiceID: "", modelID: "model_quick_b", problem: .noVoice))
        #expect(!ElevenLabsVoice.Problem.noModel.text.isEmpty)
    }

    @Test func modelsFromTheAccount() throws {
        let json = #"""
        [
          {"model_id":"model_slow_a","name":"Rich","can_do_text_to_speech":true,"can_use_style":true,"can_use_speaker_boost":true,
           "token_cost_factor":1.0,"languages":[{"language_id":"en"},{"language_id":"de"}],"maximum_text_length_per_request":5000},
          {"model_id":"model_fast_b","name":"Quick","can_do_text_to_speech":true,"token_cost_factor":0.5,
           "languages":[{"language_id":"en"},{"language_id":"de"}]},
          {"model_id":"model_en_c","name":"English","can_do_text_to_speech":true,"token_cost_factor":0.3,"languages":[{"language_id":"en"}]},
          {"model_id":"model_alpha_d","name":"Preview","can_do_text_to_speech":true,"requires_alpha_access":true,"token_cost_factor":0.1,
           "languages":[{"language_id":"de"}]},
          {"model_id":"model_sts_e","name":"Changer","can_do_text_to_speech":false,"languages":[{"language_id":"de"}]},
          {"model_id":"bad id!","can_do_text_to_speech":true}
        ]
        """#
        let models = try #require(ElevenLabsVoice.models(Data(json.utf8)))
        #expect(models.map(\.id) == ["model_slow_a", "model_fast_b", "model_en_c", "model_alpha_d", "model_sts_e"])
        #expect(models.allSatisfy { !$0.isLowLatency })
        #expect(models[0].characterLimit == 5_000)
        #expect(models[1].characterLimit == ElevenLabsVoice.defaultCharacterLimit)
        #expect(models[0].canUseStyle && !models[1].canUseStyle)
        // German: no alpha-only or English-only model, the cheapest (and quickest) first.
        #expect(ElevenLabsVoice.speechModels(models, for: .german).map(\.id) == ["model_fast_b", "model_slow_a"])
        #expect(ElevenLabsVoice.speechModels(models, for: .english).map(\.id) == ["model_en_c", "model_fast_b", "model_slow_a"])
        #expect(ElevenLabsVoice.model(picked: nil, from: models, for: .german)?.id == "model_fast_b")
        #expect(ElevenLabsVoice.model(picked: "model_slow_a", from: models, for: .german)?.id == "model_slow_a")
        // A picked English-only model doesn't speak a German check-in.
        #expect(ElevenLabsVoice.model(picked: "model_en_c", from: models, for: .german)?.id == "model_fast_b")
        #expect(ElevenLabsVoice.model(picked: nil, from: [], for: .german) == nil)
        #expect(ElevenLabsVoice.models(Data(#"{"detail":"x"}"#.utf8)) == nil)
    }

    @Test func aModelMarkedQuickComesFirst() throws {
        let json = #"""
        [
          {"model_id":"model_cheap_a","can_do_text_to_speech":true,"token_cost_factor":0.5,"concurrency_group":"standard",
           "languages":[{"language_id":"de"}]},
          {"model_id":"model_quick_b","can_do_text_to_speech":true,"token_cost_factor":1.0,"concurrency_group":"turbo",
           "languages":[{"language_id":"de-AT"}]},
          {"model_id":"model_quick_c","can_do_text_to_speech":true,"token_cost_factor":0.5,"concurrency_group":"TURBO",
           "languages":[{"language_id":"en"}]}
        ]
        """#
        let models = try #require(ElevenLabsVoice.models(Data(json.utf8)))
        #expect(models.map(\.isLowLatency) == [false, true, true])
        // The quick one first, though it costs more; the cost decides among the rest.
        #expect(ElevenLabsVoice.speechModels(models, for: .german).map(\.id) == ["model_quick_b", "model_cheap_a"])
        #expect(ElevenLabsVoice.model(picked: nil, from: models, for: .english)?.id == "model_quick_c")
    }

    // MARK: The consent

    @Test func choosingElevenLabsAsksOnceAndAgainWhenTheTextChanges() {
        // Nothing stored, or 1.9.0's switch off: no consent.
        #expect(CallVoiceChoice.consentedVersion(nil) == 0)
        #expect(!CallVoiceChoice.isConsented(nil))
        #expect(!CallVoiceChoice.isConsented(false))
        #expect(!CallVoiceChoice.isConsented("yes"))
        // 1.9.0's switch on was version 1; Allow stores the version asked now.
        #expect(CallVoiceChoice.consentedVersion(true) == 1)
        #expect(CallVoiceChoice.consentedVersion(CallVoiceChoice.consentVersion) == CallVoiceChoice.consentVersion)
        #expect(CallVoiceChoice.isConsented(CallVoiceChoice.consentVersion))
        #expect(CallVoiceChoice.consentedVersion(-3) == 0)
        #expect(CallVoiceChoice.consentedVersion(Double.nan) == 0)
        // A yes to an older text doesn't count once what is sent changes – 1.9.0's yes (check-ins
        // only) is asked again now that Ask Nina's spoken answers go there too.
        #expect(!CallVoiceChoice.isConsented(CallVoiceChoice.consentVersion - 1))
        #expect(CallVoiceChoice.consentVersion == 2)
        #expect(!CallVoiceChoice.isConsented(true))
        #expect(CallVoiceChoice.consentMessage(hasKey: true).contains("Ask Nina"))
        // The question names what goes there and what never does, and the shared key.
        let message = CallVoiceChoice.consentMessage(hasKey: true)
        #expect(CallVoiceChoice.consentTitle.contains("ElevenLabs"))
        #expect(message.contains("sentences") && message.contains("Never your voice") && message.contains("Apple Health"))
        #expect(message.contains("already saved"))
        #expect(CallVoiceChoice.consentMessage(hasKey: false).contains("paste your ElevenLabs key"))
    }

    @Test func theNoteSaysWhatIsStillMissing() {
        var settings = CallSettings(usesElevenLabs: true)
        #expect(CallVoiceChoice.note(settings, consented: false, hasKey: true).hasPrefix("Allow sending"))
        #expect(CallVoiceChoice.note(settings, consented: true, hasKey: false).hasPrefix("Add your ElevenLabs key"))
        // Consent and key there, the lists not in yet: Nina picks – no "Choose" step.
        #expect(CallVoiceChoice.note(settings, consented: true, hasKey: true).hasPrefix("Nina picks a voice"))
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true) == .device)
        settings.voiceID = "VoiceStd1"
        settings.modelID = "model_quick_b"
        #expect(CallVoiceChoice.note(settings, consented: true, hasKey: true).isEmpty)
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true) == .elevenLabs(voice: "VoiceStd1", model: "model_quick_b"))
        // This device's voice: nothing to say, nothing sent – the picks and the consent stay.
        settings.usesElevenLabs = false
        #expect(CallVoiceChoice.note(settings, consented: true, hasKey: true).isEmpty)
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true) == .device)
    }

    @Test func theMonthsCharacters() throws {
        let json = #"{"character_count":1200,"character_limit":40000,"next_character_count_reset_unix":1900000000}"#
        let allowance = try #require(ElevenLabsVoice.allowance(Data(json.utf8)))
        #expect(allowance.used == 1_200 && allowance.limit == 40_000 && allowance.left == 38_800)
        #expect(allowance.renews == Date(timeIntervalSince1970: 1_900_000_000))
        #expect(abs(allowance.share - 0.03) < 0.000_1)
        #expect(ElevenLabsVoice.fits(38_800, in: allowance))
        #expect(!ElevenLabsVoice.fits(38_801, in: allowance))
        #expect(ElevenLabsVoice.fits(1_000_000, in: nil))
        #expect(ElevenLabsVoice.allowance(Data("{}".utf8)) == nil)
    }

    // MARK: Failures

    @Test func whatEachAnswerMeans() {
        func problem(_ status: Int, _ body: String = "", audio: Bool = false) -> ElevenLabsVoice.Problem? {
            ElevenLabsVoice.Problem.from(status: status, body: Data(body.utf8), audio: audio)
        }
        #expect(problem(200, String(repeating: "x", count: 600), audio: true) == nil)
        #expect(problem(200, "{}", audio: true) == .noAudio)
        #expect(problem(200, "{}") == nil)
        #expect(problem(401, #"{"detail":{"status":"quota_exceeded"}}"#) == .usedUp)
        #expect(problem(401) == .wrongKey)
        #expect(problem(401, #"{"detail":{"status":"missing_permissions"}}"#) == .missingPermission(""))
        #expect(problem(402) == .voiceNotAllowed)
        #expect(problem(403) == .voiceNotAllowed)
        #expect(problem(404) == .voiceMissing)
        #expect(problem(400, #"{"detail":{"status":"voice_not_found"}}"#) == .voiceMissing)
        #expect(problem(429) == .busy)
        #expect(problem(503) == .busy)
        #expect(problem(422) == .other(422))
        // Busy or slow: this line in the device's voice, ElevenLabs again for the next. Used up or a
        // wrong key: the device's voice for the rest of the check-in.
        #expect(!ElevenLabsVoice.Problem.busy.stopsEverything)
        #expect(!ElevenLabsVoice.Problem.timedOut.stopsEverything)
        #expect(ElevenLabsVoice.Problem.usedUp.stopsEverything)
        #expect(ElevenLabsVoice.Problem.wrongKey.stopsEverything)
        #expect(ElevenLabsVoice.Problem.other(422).text.contains("422"))
    }

    @Test func aKeyWithoutAPermissionSaysWhichOne() {
        func problem(_ body: String) -> ElevenLabsVoice.Problem? {
            ElevenLabsVoice.Problem.from(status: 401, body: Data(body.utf8))
        }
        let voices = #"{"detail":{"status":"missing_permissions","message":"The API key you used is missing the permission voices_read to execute this operation."}}"#
        #expect(problem(voices) == .missingPermission("voices_read"))
        #expect(problem(#"{"detail":{"status":"missing_permissions","message":"missing the permission text_to_speech"}}"#)
            == .missingPermission("text_to_speech"))
        // A permission Nina doesn't know by name is still read from the sentence.
        #expect(problem(#"{"detail":{"status":"missing_permissions","message":"missing permission speech_history_read"}}"#)
            == .missingPermission("speech_history_read"))
        let voicesText = ElevenLabsVoice.Problem.missingPermission("voices_read").text
        #expect(voicesText.contains("\u{201C}Voices\u{201D}") && voicesText.contains("API Keys"))
        #expect(ElevenLabsVoice.Problem.missingPermission("text_to_speech").text.contains("Text to Speech"))
        // Unknown: what Nina needs at least.
        let unknown = ElevenLabsVoice.Problem.missingPermission("").text
        #expect(unknown.contains("Text to Speech") && unknown.contains("Voices"))
        #expect(!unknown.contains("User"))
        #expect(ElevenLabsVoice.Problem.missingPermission("voices_read").stopsEverything)
    }

    @Test func withoutTheModelListTheAccountsDefaultModelSpeaks() throws {
        let voices = [ElevenLabsVoice.Voice(id: "VoiceStd1", name: "Ada", gender: .female, languages: ["de"])]
        // The key may not read the models ("Models" permission): a voice is enough.
        let picks = ElevenLabsVoice.picks(voiceID: "", modelID: "", voices: voices, models: [], language: .german,
                                          modelsReadable: false)
        #expect(picks == .init(voiceID: "VoiceStd1", modelID: ElevenLabsVoice.accountDefaultModel))
        #expect(ElevenLabsVoice.picks(voiceID: "", modelID: "", voices: [], models: [], language: .german,
                                      modelsReadable: false).problem == .noVoice)
        // The check-in then speaks with it – and names no model in the request.
        var settings = CallSettings()
        settings.usesElevenLabs = true
        settings.voiceID = picks.voiceID
        settings.modelID = picks.modelID
        #expect(CallVoiceChoice.choice(settings, consented: true, hasKey: true)
            == .elevenLabs(voice: "VoiceStd1", model: ElevenLabsVoice.accountDefaultModel))
        let speech = ElevenLabsVoice.Speech(text: "Hi", voice: "VoiceStd1", model: ElevenLabsVoice.Model(id: ElevenLabsVoice.accountDefaultModel))
        let body = speech.body.jsonString
        #expect(!body.contains("model_id") && !body.contains(ElevenLabsVoice.accountDefaultModel))
        #expect(speech.request(apiKey: "k") != nil)
        // Once the list can be read, Nina picks a real model again.
        let models = [ElevenLabsVoice.Model(id: "model_rich_a", languages: ["en", "de"])]
        #expect(ElevenLabsVoice.picks(voiceID: "VoiceStd1", modelID: ElevenLabsVoice.accountDefaultModel, voices: voices,
                                      models: models, language: .german).modelID == "model_rich_a")
    }

    @Test func saysWhatIsSent() {
        #expect(ElevenLabsVoice.sent.contains { $0.contains("sentences Nina says") })
        #expect(ElevenLabsVoice.sent.contains { $0.contains("voice and speech model Nina uses") })
        #expect(ElevenLabsVoice.notSent.contains { $0.hasPrefix("Your voice") })
        #expect(ElevenLabsVoice.notSent.contains("Apple Health values"))
        #expect(ElevenLabsVoice.notSent.contains("Photos"))
        // Off until switched on in Nina, whatever another app has.
        #expect(CallSettings().usesElevenLabs == false)
    }
}
