import Foundation

// Round 10 ("Nina calls you"): the check-in's settings. All of them belong to this device only
// (UserDefaults `nina.call.*`, never synced, never in the CloudKit schema): the evening check-in is
// off until it is switched on here, and only an iPhone or iPad can talk – never the Mac or the
// watch. ElevenLabs stays off until it is chosen in Nina and allowed there (one step: choosing it
// asks for the consent, `CallVoiceChoice.consentKey`), even when another Binisoft app already has
// a key: a key from another app is no consent to send Nina's sentences there.

/// The language Nina speaks and listens in: the food-name language (German food names → German
/// speech recognition and voice). Buttons and labels on screen stay English.
public enum CallLanguage: String, Codable, Sendable, CaseIterable {
    case english = "en"
    case german = "de"

    public init(_ food: FoodLanguage) {
        self = food == .german ? .german : .english
    }

    /// Speech recognition locales to try, best first: the device's own variant of the language
    /// when it has one ("de-AT" on an Austrian iPhone), then the usual ones. The app takes the first
    /// the recognizer supports (`SpeechTranscriber.supportedLocales`).
    public func recognitionLocales(device: String = "") -> [String] {
        let usual: [String] = self == .german ? ["de-AT", "de-DE", "de-CH"] : ["en-GB", "en-US", "en-AU"]
        let own = device.replacingOccurrences(of: "_", with: "-")
        var result: [String] = []
        if own.lowercased().hasPrefix(rawValue + "-") { result.append(own) }
        for locale in usual where !result.contains(where: { $0.caseInsensitiveCompare(locale) == .orderedSame }) {
            result.append(locale)
        }
        return result
    }

    /// The device voice's language when ElevenLabs is off or doesn't answer (`AVSpeechSynthesisVoice`).
    public var systemVoiceLanguages: [String] {
        self == .german ? ["de-AT", "de-DE"] : ["en-GB", "en-US"]
    }
}

/// The devices Nina can run on, as far as a check-in cares.
public enum CallDevice: String, Sendable, CaseIterable {
    case phone, pad, mac, watch

    /// Talking to Nina needs the microphone, speech recognition and the call screen: iPhone and
    /// iPad only in this first version.
    public var canTalk: Bool { self == .phone || self == .pad }
}

/// This device's check-in settings, as plain values.
public struct CallSettings: Equatable, Sendable {
    /// The UserDefaults keys (device-only).
    public enum Key {
        /// "Evening check-in" (Bool, off until switched on).
        public static let ring = "nina.call.ring"
        /// Its time, minutes after midnight (Int, 20:30).
        public static let minutes = "nina.call.minutes"
        /// Quiet hours: no check-in from `quietStart` to `quietEnd` (Int minutes; 22:00–07:00).
        public static let quietStart = "nina.call.quietStart"
        public static let quietEnd = "nina.call.quietEnd"
        /// Voice: ElevenLabs (Bool, off until chosen; it speaks only with its own consent,
        /// `CallVoiceChoice.consentKey`, which is kept apart from this switch).
        public static let elevenLabs = "nina.call.elevenLabs"
        /// The ElevenLabs voice and model from the account's own lists: Nina's picks
        /// (`ElevenLabsVoice.picks`) until the person changes them ("" = the lists weren't in yet).
        public static let voiceID = "nina.call.voiceID"
        public static let modelID = "nina.call.modelID"
        /// "In 30 min" on the check-in: the moment it comes again (Double, seconds since 1970).
        public static let snoozedUntil = "nina.call.snoozedUntil"
        /// "Not today": the diary day it was said on (String, "2026-12-24").
        public static let skippedDay = "nina.call.skippedDay"
        /// The on-device speech model was downloaded for this language (String, "de"/"en"), so the
        /// first check-in doesn't wait for it.
        public static let speechReady = "nina.call.speechReady"
        /// "When little is logged" (Bool, on): the evening check-in also comes when every main meal
        /// has food but less than half of the day's kcal target is logged. Off: only open meals ring.
        public static let littleLogged = "nina.call.littleLogged"
        /// "Spoken language" (String: "" follows the food-name language, "en", "de").
        public static let language = "nina.call.language"
        /// "Ring like an alarm" (Bool, off): the evening check-in rings as an AlarmKit alarm on
        /// this iPhone or iPad instead of a notification (`CallAlarmPlan`; the alarms Nina set are
        /// kept under `CallAlarmPlan.recordsKey`).
        public static let ringAsAlarm = "nina.call.ringAsAlarm"

        public static let all = [ring, minutes, quietStart, quietEnd, elevenLabs, voiceID, modelID, snoozedUntil, skippedDay, speechReady,
                                 littleLogged, language, ringAsAlarm]
    }

    public static let defaultMinutes = 20 * 60 + 30
    public static let defaultQuietStart = 22 * 60
    public static let defaultQuietEnd = 7 * 60

    public var ring: Bool
    public var minutes: Int
    public var quietStart: Int
    public var quietEnd: Int
    public var usesElevenLabs: Bool
    public var voiceID: String
    public var modelID: String
    public var snoozedUntil: Date?
    public var skippedDay: DayKey?
    /// The language the speech model was downloaded for, nil before.
    public var speechReady: CallLanguage?
    /// The evening check-in also rings when little is logged (not only for open meals).
    public var ringsWhenLittleLogged: Bool
    /// The language picked in Settings; nil follows the food-name language (`language(food:)`).
    public var spokenLanguage: CallLanguage?
    /// The evening check-in rings like an alarm (also on silent and in a Focus) – only where the
    /// device allows Nina's alarms; otherwise, and when off, it is a notification.
    public var ringsAsAlarm: Bool

    public init(ring: Bool = false, minutes: Int = CallSettings.defaultMinutes, quietStart: Int = CallSettings.defaultQuietStart,
                quietEnd: Int = CallSettings.defaultQuietEnd, usesElevenLabs: Bool = false, voiceID: String = "",
                modelID: String = "", snoozedUntil: Date? = nil, skippedDay: DayKey? = nil, speechReady: CallLanguage? = nil,
                ringsWhenLittleLogged: Bool = true, spokenLanguage: CallLanguage? = nil, ringsAsAlarm: Bool = false) {
        self.ring = ring
        self.minutes = CallSettings.clampedMinutes(minutes)
        self.quietStart = CallSettings.clampedMinutes(quietStart)
        self.quietEnd = CallSettings.clampedMinutes(quietEnd)
        self.usesElevenLabs = usesElevenLabs
        self.voiceID = voiceID
        self.modelID = modelID
        self.snoozedUntil = snoozedUntil
        self.skippedDay = skippedDay
        self.speechReady = speechReady
        self.ringsWhenLittleLogged = ringsWhenLittleLogged
        self.spokenLanguage = spokenLanguage
        self.ringsAsAlarm = ringsAsAlarm
    }

    /// Reads the stored values (`value(key)`: UserDefaults' `object(forKey:)`); anything missing
    /// or of the wrong type is its default.
    public init(reading value: (String) -> Any?) {
        func bool(_ key: String, _ fallback: Bool) -> Bool { value(key) as? Bool ?? fallback }
        func int(_ key: String, _ fallback: Int) -> Int { (value(key) as? Int) ?? (value(key) as? Double).map { Int($0) } ?? fallback }
        func text(_ key: String) -> String { value(key) as? String ?? "" }
        let snooze = (value(Key.snoozedUntil) as? Double) ?? (value(Key.snoozedUntil) as? Int).map(Double.init)
        self.init(ring: bool(Key.ring, false), minutes: int(Key.minutes, CallSettings.defaultMinutes),
                  quietStart: int(Key.quietStart, CallSettings.defaultQuietStart), quietEnd: int(Key.quietEnd, CallSettings.defaultQuietEnd),
                  usesElevenLabs: bool(Key.elevenLabs, false), voiceID: text(Key.voiceID), modelID: text(Key.modelID),
                  snoozedUntil: snooze.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil },
                  skippedDay: DayKey(text(Key.skippedDay)), speechReady: CallLanguage(rawValue: text(Key.speechReady)),
                  ringsWhenLittleLogged: bool(Key.littleLogged, true), spokenLanguage: CallLanguage(rawValue: text(Key.language)),
                  ringsAsAlarm: bool(Key.ringAsAlarm, false))
    }

    /// Every value to store, by key (a nil value: remove the key).
    public var stored: [(key: String, value: Any?)] {
        [
            (Key.ring, ring), (Key.minutes, minutes), (Key.quietStart, quietStart), (Key.quietEnd, quietEnd),
            (Key.elevenLabs, usesElevenLabs), (Key.voiceID, voiceID), (Key.modelID, modelID),
            (Key.snoozedUntil, snoozedUntil?.timeIntervalSince1970), (Key.skippedDay, skippedDay?.rawValue),
            (Key.speechReady, speechReady?.rawValue), (Key.littleLogged, ringsWhenLittleLogged),
            (Key.language, spokenLanguage?.rawValue), (Key.ringAsAlarm, ringsAsAlarm),
        ]
    }

    /// The language Nina speaks and listens in: the one picked in Settings, else the food-name language.
    public func language(food: FoodLanguage) -> CallLanguage {
        spokenLanguage ?? CallLanguage(food)
    }

    /// The evening check-in can ring on this device: switched on here, and a device that can talk.
    public func rings(on device: CallDevice) -> Bool { ring && device.canTalk }

    /// Whether `minutes` (0..<1440 on the clock) falls in the quiet hours. They may run across
    /// midnight (22:00–07:00); the same start and end means no quiet hours.
    public func isQuiet(_ minutes: Int) -> Bool {
        CallSettings.isQuiet(minutes, from: quietStart, to: quietEnd)
    }

    public static func isQuiet(_ minutes: Int, from start: Int, to end: Int) -> Bool {
        let value = clampedMinutes(minutes)
        if start == end { return false }
        return start < end ? (value >= start && value < end) : (value >= start || value < end)
    }

    /// The evening time falls into the quiet hours: Settings says so ("Nina stays quiet then").
    public var timeIsQuiet: Bool { isQuiet(minutes) }

    static func clampedMinutes(_ minutes: Int) -> Int { ((minutes % 1440) + 1440) % 1440 }
}
