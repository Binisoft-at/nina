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
        #expect(problem(401, #"{"detail":{"status":"missing_permissions"}}"#) == .missingPermission)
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

    @Test func saysWhatIsSent() {
        #expect(ElevenLabsVoice.sent.contains { $0.contains("sentences Nina says") })
        #expect(ElevenLabsVoice.notSent.contains { $0.hasPrefix("Your voice") })
        #expect(ElevenLabsVoice.notSent.contains("Apple Health values"))
        #expect(ElevenLabsVoice.notSent.contains("Photos"))
        // Off until switched on in Nina, whatever another app has.
        #expect(CallSettings().usesElevenLabs == false)
    }
}
