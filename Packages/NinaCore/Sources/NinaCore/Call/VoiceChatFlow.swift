import Foundation

// Build 85 (owner: "talk to Nina should be the same input screen I talk to her"): Ask Nina's voice
// mode on iPhone and iPad as a state machine, like the check-in's `CallFlow`. The app
// (App/Sources/AI/AskNina+Voice.swift) feeds it what the recognizer heard, Nina finished a line, a
// tap, Ask Nina's answer arrived, the clock – and carries out its effects: say a line, listen,
// send the words as the person's message, confirm or decline a preview, end.
//
// Hands-free: the microphone listens, a pause (or "that's all", or a tap on 🎙) sends the words,
// Nina's answer is read out, then she listens again – until Stop, a long silence, typing, a call or
// the screen closing. Turn-taking as in the check-in: never listening while Nina speaks. A preview
// card (food to add) is never saved without a spoken "yes" (`CallWords`) or a tap on Confirm; a
// "no" declines it. A check-in opened in Ask Nina starts with its opening line (`CallScript`).

/// Ask Nina's voice mode, from the 🎙 tap to Stop.
public struct VoiceChatFlow: Equatable, Sendable {
    /// What the microphone listens for.
    public enum Purpose: Equatable, Sendable {
        /// The person's next message: a question, food, anything.
        case message
        /// "Yes" or "no" for the preview card with this id.
        case confirm(String)
    }

    public enum Phase: Equatable, Sendable {
        case off
        /// A check-in opened by a link: its opening is on screen, the microphone waits for the 🎙 tap.
        case ready
        case speaking
        case listening(Purpose)
        /// Nina's answer is on its way (or a confirmed preview is being saved).
        case waiting
    }

    /// Why voice mode ended.
    public enum Ending: String, Sendable {
        case byPerson, silence, typing, interrupted, problem, finished
    }

    public enum Event: Equatable, Sendable {
        /// Voice mode on: `opening` (a check-in's first line) is said first; then the microphone
        /// listens – unless `listens` is false (a stale ring: all is logged), then it ends after it.
        case start(opening: CallLine?, listens: Bool)
        /// A check-in opened by a link: the opening waits for the 🎙 tap (a link never opens the
        /// microphone by itself).
        case prepare(opening: CallLine)
        /// 🎙: start; while Nina speaks: stop her and listen; while listening: send what was heard
        /// (nothing heard: stop).
        case micTapped
        case stopTapped
        /// The person typed in the field or put the keyboard up.
        case typing
        case heard(String, isFinal: Bool)
        case finishedSpeaking
        /// ElevenLabs didn't answer or refused: the current line again with the device's voice.
        case voiceFailed
        case listenFailed(CallFlow.Problem)
        /// A request started – the flow's own message, or a tap elsewhere in the chat.
        case requestStarted
        /// Ask Nina's answer arrived: `reply` as Nina says it (`SpokenReply`); `proposal`: the id of
        /// a preview that waits for Confirm.
        case answered(reply: String, proposal: String?)
        /// No answer came: an error (said in one line) – or, `quietly`, the person stopped it.
        case answerFailed(quietly: Bool)
        /// The app confirmed the preview the person said yes to (`saved`: the store took it).
        case confirmed(saved: Bool)
        /// The preview Nina asked about was confirmed or declined by a tap.
        case proposalSettled
        /// A phone call, Siri, the app in the background or the screen closing.
        case interrupted
        case tick
    }

    public enum Effect: Equatable, Sendable {
        case speak(CallLine)
        case stopSpeaking
        case listen
        case stopListening
        /// The words go to Ask Nina as the person's message.
        case send(String)
        /// Confirm (a spoken yes) or decline (a no) the preview card.
        case confirm(String)
        case decline(String)
        case useSystemVoice
        case keepAwake(Bool)
        case end(Ending)
    }

    /// Seconds.
    public enum Timing {
        /// After Nina's answer: no word this long and the microphone goes (voice mode ends).
        public static let silence: Double = 8
        /// The message is sent this long after the last new word.
        public static let endOfTurn: Double = CallFlow.Timing.endOfTurn
        /// "Yes" or "no" ends this long after the last new word.
        public static let endOfAnswer: Double = CallFlow.Timing.endOfAnswer
        public static let longestTurn: Double = CallFlow.Timing.longestTurn
        /// "Shall I add these?" waits this long, then the card waits for a tap.
        public static let confirmWait: Double = CallFlow.Timing.confirmWait
        /// Past this voice mode stops waiting for the answer (Ask Nina has its own limits).
        public static let answerFailsafe: Double = 180
    }

    // MARK: State

    public let language: CallLanguage
    public private(set) var phase: Phase = .off
    /// The line Nina is saying.
    public private(set) var speaking: CallLine?
    /// The words of the current turn (shown in the field while listening).
    public private(set) var transcript = ""
    /// The device's voice speaks (ElevenLabs is off or failed).
    public private(set) var usesSystemVoice: Bool
    /// Why the microphone couldn't listen last (the strip says it).
    public private(set) var problem: CallFlow.Problem?
    /// The check-in's opening that waits for the 🎙 tap (`prepare`).
    public private(set) var pendingOpening: CallLine?
    public private(set) var lastEnding: Ending?

    private var afterSpeech: Purpose?
    private var endAfterSpeech: Ending?
    private var micOn = false
    private var listenStarted: Date?
    private var lastHeard: Date?
    private var waitingSince: Date?
    private var confirmRetries = 0

    public init(language: CallLanguage, usesSystemVoice: Bool = true) {
        self.language = language
        self.usesSystemVoice = usesSystemVoice
    }

    /// Voice mode runs (not off, not waiting for the 🎙 tap).
    public var isOn: Bool {
        switch phase {
        case .off, .ready: false
        default: true
        }
    }

    public var isListening: Bool { micOn }

    /// Nina waits for "yes" or "no" about this preview.
    public var confirming: String? {
        if case .listening(.confirm(let id)) = phase { return id }
        if phase == .speaking, case .confirm(let id)? = afterSpeech { return id }
        return nil
    }

    /// When the app should send `.tick` next (nil: no timer runs).
    public var nextDeadline: Date? {
        switch phase {
        case .listening(let purpose):
            guard micOn, let started = listenStarted else { return nil }
            if let heard = lastHeard, !transcript.isEmpty {
                let pause = purpose == .message ? Timing.endOfTurn : Timing.endOfAnswer
                return min(heard.addingTimeInterval(pause), started.addingTimeInterval(Timing.longestTurn))
            }
            return started.addingTimeInterval(purpose == .message ? Timing.silence : Timing.confirmWait)
        case .waiting:
            return waitingSince?.addingTimeInterval(Timing.answerFailsafe)
        default:
            return nil
        }
    }

    // MARK: Events

    public mutating func handle(_ event: Event, now: Date) -> [Effect] {
        switch event {
        case .start(let opening, let listens):
            guard phase == .off || phase == .ready else { return [] }
            problem = nil
            lastEnding = nil
            confirmRetries = 0
            let line = opening ?? pendingOpening
            pendingOpening = nil
            var effects: [Effect] = [.keepAwake(true)]
            if let line {
                effects += say(line, then: listens ? .message : nil, ending: listens ? nil : .finished)
            } else {
                effects += startListening(.message, now: now)
            }
            return effects
        case .prepare(let opening):
            guard !isOn else { return [] }
            phase = .ready
            pendingOpening = opening
            return []
        case .micTapped:
            switch phase {
            case .off, .ready:
                return handle(.start(opening: nil, listens: true), now: now)
            case .speaking:
                let purpose = afterSpeech ?? .message
                var effects = silence()
                effects += startListening(purpose, now: now)
                return effects
            case .listening(let purpose):
                guard !transcript.isEmpty else { return end(.byPerson) }
                return endTurn(purpose, now: now)
            case .waiting:
                return []
            }
        case .stopTapped:
            guard phase != .off else { return [] }
            return end(.byPerson)
        case .typing:
            guard phase != .off else { return [] }
            return end(.typing)
        case .interrupted:
            guard phase != .off else { return [] }
            return end(.interrupted)
        case .heard(let text, let isFinal):
            return heard(text, isFinal: isFinal, now: now)
        case .finishedSpeaking:
            guard speaking != nil else { return [] }
            speaking = nil
            if let ending = endAfterSpeech { return end(ending) }
            guard let purpose = afterSpeech else { return end(.finished) }
            afterSpeech = nil
            return startListening(purpose, now: now)
        case .voiceFailed:
            guard !usesSystemVoice else { return [] }
            usesSystemVoice = true
            guard let line = speaking else { return [.useSystemVoice] }
            return [.useSystemVoice, .speak(line)]
        case .listenFailed(let failure):
            guard micOn else { return [] }
            micOn = false
            listenStarted = nil
            problem = failure
            return say(CallScript.problem(failure, language: language), then: nil, ending: .problem)
        case .requestStarted:
            guard case .listening = phase else { return [] }
            var effects = silence()
            phase = .waiting
            waitingSince = now
            return effects
        case .answered(let reply, let proposal):
            guard phase == .waiting else { return [] }
            waitingSince = nil
            confirmRetries = 0
            var text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            if proposal != nil { text += (text.isEmpty ? "" : " ") + VoiceChatScript.confirmQuestion(language) }
            let purpose: Purpose = proposal.map { .confirm($0) } ?? .message
            guard !text.isEmpty else { return startListening(purpose, now: now) }
            return say(CallLine(.reply, text, language: language), then: purpose)
        case .answerFailed(let quietly):
            guard phase == .waiting else { return [] }
            waitingSince = nil
            if quietly { return end(.byPerson) }
            return say(VoiceChatScript.failed(language), then: nil, ending: .problem)
        case .confirmed(let saved):
            guard phase == .waiting else { return [] }
            waitingSince = nil
            if saved { return say(CallScript.line(.done, language: language), then: .message) }
            return say(VoiceChatScript.saveFailed(language), then: nil, ending: .problem)
        case .proposalSettled:
            switch phase {
            case .listening(.confirm):
                var effects = silence()
                effects += startListening(.message, now: now)
                return effects
            case .speaking:
                if case .confirm? = afterSpeech { afterSpeech = .message }
                return []
            default:
                return []
            }
        case .tick:
            return tick(now: now)
        }
    }

    // MARK: Steps

    private mutating func heard(_ text: String, isFinal: Bool, now: Date) -> [Effect] {
        guard micOn, case .listening(let purpose) = phase else { return [] }
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if words != transcript {
            transcript = words
            lastHeard = now
        }
        guard !words.isEmpty else { return [] }
        if CallWords.endsTurn(words, language: language) { return endTurn(purpose, now: now) }
        if isFinal, case .confirm = purpose, CallWords.answer(words, language: language) != .unclear {
            return endTurn(purpose, now: now)
        }
        return []
    }

    private mutating func tick(now: Date) -> [Effect] {
        guard let deadline = nextDeadline, now >= deadline else { return [] }
        switch phase {
        case .listening(let purpose):
            // Nothing said: the microphone goes (a preview waits for a tap) – voice mode ends quietly.
            if transcript.isEmpty { return end(.silence) }
            return endTurn(purpose, now: now)
        case .waiting:
            return end(.problem)
        default:
            return []
        }
    }

    /// The turn is over: what was said decides what comes next.
    private mutating func endTurn(_ purpose: Purpose, now: Date) -> [Effect] {
        let said = CallWords.withoutEnding(transcript, language: language)
        transcript = ""
        lastHeard = nil
        listenStarted = nil
        switch purpose {
        case .message:
            guard VoiceChatScript.saysSomething(said) else { return end(.silence) }
            return send(said, now: now)
        case .confirm(let id):
            switch CallWords.answer(said, language: language) {
            case .yes:
                var effects = silence()
                phase = .waiting
                waitingSince = now
                effects.append(.confirm(id))
                return effects
            case .no:
                var effects = silence()
                effects.append(.decline(id))
                return effects + say(VoiceChatScript.declined(language), then: .message)
            case .change:
                // "No, the pizza was half": the preview goes, the words go to Nina as they were said.
                var effects = silence()
                effects.append(.decline(id))
                return effects + send(said, now: now)
            case .unclear:
                // More food or a question ("and a coffee"): a message for Nina; the card stays.
                if VoiceChatScript.saysSomething(said) { return send(said, now: now) }
                if confirmRetries == 0 {
                    confirmRetries += 1
                    return say(VoiceChatScript.confirmAgain(language), then: .confirm(id))
                }
                // Still no answer: the microphone goes, the card waits for a tap.
                return end(.silence)
            }
        }
    }

    private mutating func send(_ words: String, now: Date) -> [Effect] {
        var effects = silence()
        phase = .waiting
        waitingSince = now
        effects.append(.send(words))
        return effects
    }

    /// Nina says `line`; afterwards the microphone listens for `purpose` – or voice mode ends with
    /// `ending`.
    private mutating func say(_ line: CallLine, then purpose: Purpose?, ending: Ending? = nil) -> [Effect] {
        var effects = stopMic()
        if speaking != nil { effects.append(.stopSpeaking) }
        speaking = line
        phase = .speaking
        afterSpeech = purpose
        endAfterSpeech = ending
        listenStarted = nil
        effects.append(.speak(line))
        return effects
    }

    private mutating func startListening(_ purpose: Purpose, now: Date) -> [Effect] {
        transcript = ""
        lastHeard = nil
        listenStarted = now
        phase = .listening(purpose)
        micOn = true
        return [.listen]
    }

    private mutating func end(_ ending: Ending) -> [Effect] {
        var effects = silence()
        phase = .off
        pendingOpening = nil
        waitingSince = nil
        lastEnding = ending
        effects += [.keepAwake(false), .end(ending)]
        return effects
    }

    private mutating func stopMic() -> [Effect] {
        guard micOn else { return [] }
        micOn = false
        return [.stopListening]
    }

    /// Nina stops speaking and the microphone goes off.
    private mutating func silence() -> [Effect] {
        var effects = stopMic()
        if speaking != nil { effects.append(.stopSpeaking) }
        speaking = nil
        afterSpeech = nil
        endAfterSpeech = nil
        listenStarted = nil
        transcript = ""
        lastHeard = nil
        return effects
    }
}

/// Voice mode's own lines and words.
public enum VoiceChatScript {
    /// After an answer with a preview card: "Shall I add these?"
    public static func confirmQuestion(_ language: CallLanguage) -> String {
        language == .german ? "Soll ich das eintragen?" : "Shall I add these?"
    }

    static func confirmAgain(_ language: CallLanguage) -> CallLine {
        CallLine(.confirmAgain, language == .german ? "Soll ich das eintragen? Sag ja oder nein – oder tipp auf Confirm."
                                                    : "Shall I add these? Say yes or no – or tap Confirm.", language: language)
    }

    static func declined(_ language: CallLanguage) -> CallLine {
        CallLine(.cancelled, language == .german ? "Okay, ich hab nichts eingetragen – was soll ich ändern?"
                                                 : "Okay, I didn't add anything – what should I change?", language: language)
    }

    static func failed(_ language: CallLanguage) -> CallLine {
        CallLine(.problem, language == .german ? "Das hat nicht geklappt – mehr dazu am Bildschirm."
                                               : "That didn't work – the details are on screen.", language: language)
    }

    static func saveFailed(_ language: CallLanguage) -> CallLine {
        CallLine(.problem, language == .german ? "Das ließ sich nicht speichern – es wurde nichts eingetragen. Die Vorschau ist noch da."
                                               : "That didn't save – nothing was added. Your preview is still on screen.", language: language)
    }

    /// Sounds that alone are no message ("um", "äh").
    static let hesitations: Set<String> = ["um", "uh", "uhm", "umm", "hm", "hmm", "mhm", "er", "erm", "ah", "oh", "äh", "ähm",
                                           "öhm", "eh"]

    /// More than hesitation: a "yes", "hi" or "thanks" is a message too (Nina may have asked).
    public static func saysSomething(_ text: String) -> Bool {
        CallWords.words(text).contains { !hesitations.contains($0) }
    }

    /// The strip above the field (English, like every label).
    public static func status(_ flow: VoiceChatFlow) -> String {
        switch flow.phase {
        case .off:
            if let problem = flow.problem { return problem.title }
            return ""
        case .ready: return "Tap the microphone to talk"
        case .speaking:
            return flow.confirming != nil ? "Nina is asking – tap the microphone to answer" : "Nina is speaking – tap the microphone to talk"
        case .listening(.message): return "Listening…"
        case .listening(.confirm): return "Say yes to add them – or tap Confirm"
        case .waiting: return "Nina is answering…"
        }
    }
}

/// Build 85: how Talk to Nina starts in Ask Nina – the same rules as the check-in screen
/// (`CallFlow`): a link waits for the 🎙 tap; the check-in (its notification, its alarm, a reason)
/// says its opening line first; a ring answered after everything was logged only says "all done";
/// the app's own 🎙 just listens.
public enum VoiceChatStart {
    public static func event(origin: CallFlow.Origin, reason: String?, stillNeeded: Bool, opening: CallLine) -> VoiceChatFlow.Event {
        let answersARing = origin == .notification || reason != nil
        if answersARing, !stillNeeded {
            return .start(opening: CallScript.line(.allDone, language: opening.language), listens: false)
        }
        if origin == .link { return .prepare(opening: opening) }
        if answersARing { return .start(opening: opening, listens: true) }
        return .start(opening: nil, listens: true)
    }

    /// What Ask Nina hears (as an app note, once per chat) when the person talks: misheard words
    /// are possible, answers are read out – and, for a check-in, how Nina opened it.
    public static func aiNote(opening: String?) -> String {
        var note = "The person is talking to you by voice now: their words come from on-device speech recognition, "
            + "so a word may be misheard – read it generously and ask when unsure. Your answers are read out: "
            + "keep them short and spoken, two or three sentences, no tables. Logging works as always: "
            + "propose_changes shows the preview, and nothing is saved until they say yes or tap Confirm."
        if let opening, !opening.isEmpty {
            note += " This is the evening check-in; you opened it with: \"\(opening)\" "
                + "Help them log what is still missing, and answer their questions."
        }
        return note
    }
}
