import Foundation

// Round 10 ("Nina calls you"): the check-in as a state machine. The app (App/Sources/Call/) feeds
// it events – what the recognizer heard, Nina finished a sentence, a tap, Nina's answer arrived,
// the clock – and carries out the effects it returns: speak a line, start or stop listening, send
// the transcript to Nina, add the reviewed meals, end. Pure and deterministic, so every path –
// timeouts, no microphone, no AI, a voice that fails – is tested without a microphone or network.
//
// Turn-taking: while Nina speaks the listener is off (every `.speak` comes after a
// `.stopListening`), a tap anywhere stops her and the turn moves on. A turn ends after a short
// silence, on Done, on "that's all" / "das war's", or after 90 s. Nothing is ever added without a
// "yes" or a tap on Add; a link alone never starts the microphone (it opens the Start screen).
//
// Build 85: a question ("how many calories do I have left?") is a question, not food
// (`CallQuestion`): the app answers it from the diary (`.answerQuestion` → `.questionAnswered`).
// Without AI – the check-in screen is the fallback when Ask Nina isn't set up – talking and typing
// still work for such questions; food then gets the line about setting up AI.

/// One check-in, from the Start screen to the end.
public struct CallFlow: Equatable, Sendable {
    // MARK: State

    public let origin: Origin
    public let language: CallLanguage
    /// Why it rang (`nina://call?reason=evening`): the check-in is about a ring, so a stale one says
    /// "all done" – also when the notification itself was tapped (a link, not Talk to Nina).
    public let reason: CallPlan.Reason?
    public private(set) var phase: Phase = .ready
    /// The line Nina is saying right now.
    public private(set) var speaking: CallLine?
    /// The device's voice speaks (ElevenLabs is off or failed).
    public private(set) var usesSystemVoice: Bool
    /// The words of the current turn (live captions).
    public private(set) var transcript = ""
    /// The words sent to Nina last (Try Again sends them again; a correction is added to them).
    public private(set) var lastSent = ""
    /// A review waits (shown, not added yet).
    public private(set) var hasReview = false

    private var prepared: (opening: CallLine, stillNeeded: Bool, problem: Problem?)?
    /// The recognizer runs (a `.listen` without its `.stopListening` yet).
    private var micOn = false
    /// No microphone or speech recognition: the check-in goes on with the keyboard.
    private var micProblem: Problem?
    /// No AI or a rejected key: nothing reaches Nina (Settings → AI helps); questions the diary can
    /// answer still get their answer.
    private var aiProblem: Problem?
    /// A question waits for its answer (`.questionAnswered`): its words and where the check-in goes on.
    private var question: (words: String, then: Purpose)?
    /// The keyboard was chosen: Nina doesn't open the microphone after she speaks.
    private var keyboardChosen = false
    private var afterSpeech: Purpose?
    private var endAfterSpeech: Ending?
    private var listenStarted: Date?
    private var lastHeard: Date?
    private var workingSince: Date?
    private var retries = 0
    private var confirmRetries = 0

    public init(origin: Origin, language: CallLanguage, usesSystemVoice: Bool = false, reason: CallPlan.Reason? = nil) {
        self.origin = origin
        self.language = language
        self.usesSystemVoice = usesSystemVoice
        self.reason = reason
    }

    public static func == (lhs: CallFlow, rhs: CallFlow) -> Bool {
        lhs.origin == rhs.origin && lhs.language == rhs.language && lhs.reason == rhs.reason && lhs.phase == rhs.phase
            && lhs.speaking == rhs.speaking
            && lhs.usesSystemVoice == rhs.usesSystemVoice && lhs.transcript == rhs.transcript && lhs.lastSent == rhs.lastSent
            && lhs.hasReview == rhs.hasReview && lhs.micOn == rhs.micOn && lhs.micProblem == rhs.micProblem
            && lhs.keyboardChosen == rhs.keyboardChosen && lhs.aiProblem == rhs.aiProblem
            && lhs.question?.words == rhs.question?.words && lhs.question?.then == rhs.question?.then
    }

    /// The check-in answers a ring (its notification, or a link that carries the ring's reason):
    /// when everything was logged meanwhile, Nina only says "all done".
    public var answersARing: Bool { origin == .notification || reason != nil }

    /// Waiting for the Start button (a link opened it).
    public var waitsForStart: Bool { phase == .ready && prepared != nil && !origin.startsAtOnce }

    /// The microphone is on.
    public var isListening: Bool { micOn }

    /// Nina opens the microphone after she speaks (not after the keyboard was chosen, and never
    /// without a microphone or speech recognition).
    public var listensAfterSpeaking: Bool { micProblem == nil && !keyboardChosen }

    /// Nina can't be reached (no AI, a rejected key): only questions the diary answers work.
    public var answersQuestionsOnly: Bool { aiProblem != nil }

    /// The screen's Talk button would open the microphone now: a microphone and speech
    /// recognition, the microphone off, and a step that listens (round 10, C2: Talk is greyed out
    /// otherwise – it would do nothing). Without AI it listens for a question (Build 85).
    public var canTalk: Bool {
        guard prepared != nil, micProblem == nil, !micOn else { return false }
        switch phase {
        case .ready, .ended, .adding, .working, .editing: return false
        default: return true
        }
    }

    /// The screen's keyboard button would show the field now (not before Start; without AI for a
    /// question).
    public var canType: Bool {
        guard prepared != nil else { return false }
        switch phase {
        case .ready, .ended, .adding, .working, .editing: return false
        default: return true
        }
    }

    /// Done ends the turn now: the microphone listens for meals, a change or "anything else"
    /// (not for the yes to a readback – that is Add, or a spoken yes).
    public var canFinishTurn: Bool {
        guard micOn, case .listening = phase else { return false }
        return true
    }

    public var isOver: Bool {
        if case .ended = phase { return true }
        return false
    }

    /// When the app should send `.tick` next (nil: no timer runs).
    public var nextDeadline: Date? {
        switch phase {
        case .listening(let purpose):
            guard micOn, let started = listenStarted else { return nil }
            if let heard = lastHeard, !transcript.isEmpty {
                return min(heard.addingTimeInterval(purpose == .meals || purpose == .correction ? Timing.endOfTurn : Timing.endOfAnswer),
                           started.addingTimeInterval(Timing.longestTurn))
            }
            return started.addingTimeInterval(purpose == .more ? Timing.moreWait : Timing.silenceBeforeSpeech)
        case .review(true):
            guard micOn, let started = listenStarted else { return nil }
            if let heard = lastHeard, !transcript.isEmpty {
                return min(heard.addingTimeInterval(Timing.endOfAnswer), started.addingTimeInterval(Timing.longestTurn))
            }
            return started.addingTimeInterval(Timing.confirmWait)
        case .working:
            return workingSince?.addingTimeInterval(Timing.ninaFailsafe)
        default:
            return nil
        }
    }

    // MARK: Events

    /// Handles one event at `now`; returns what the app should do, in order.
    public mutating func handle(_ event: Event, now: Date) -> [Effect] {
        if isOver { return [] }
        switch event {
        case .appeared(let opening, let stillNeeded, let problem):
            guard phase == .ready, prepared == nil else { return [] }
            prepared = (opening, stillNeeded, problem)
            if origin.startsAtOnce { return begin(now: now) }
            // The ring's own notification tapped after everything was logged elsewhere: "all done"
            // at once, no Start needed – the microphone stays off.
            if answersARing, !stillNeeded { return begin(now: now) }
            return []
        case .startTapped:
            guard waitsForStart else { return [] }
            return begin(now: now)
        case .finishedSpeaking:
            return speechEnded(now: now)
        case .tapped:
            guard speaking != nil else { return [] }
            return [.stopSpeaking] + speechEnded(now: now)
        case .heard(let text, let isFinal):
            return heard(text, isFinal: isFinal, now: now)
        case .doneTapped:
            guard case .listening(let purpose) = phase, micOn else { return [] }
            return endTurn(purpose, now: now)
        case .keyboardTapped:
            return toKeyboard()
        case .talkTapped:
            guard micProblem == nil else { return [] }
            switch phase {
            case .ended, .adding, .working, .editing: return []
            default: break
            }
            keyboardChosen = false
            var effects = silence()
            effects += startListening(hasReview ? .confirm : .meals, now: now)
            return effects
        case .listenFailed(let problem):
            guard micOn else { return [] }
            micOn = false
            listenStarted = nil
            if problem == .noMicrophone || problem == .noSpeechRecognition { micProblem = problem }
            return fail(problem)
        case .typed(let text):
            let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty else { return [] }
            switch phase {
            case .typing, .listening, .problem, .done, .greeting, .review:
                if CallQuestion.isQuestion(words) {
                    return ask(words, then: hasReview ? .confirm : (phase == .done ? .more : .meals))
                }
                // Without AI food can't be worked out: Nina says so again.
                if let aiProblem { return fail(aiProblem) }
                // Typed while a review waits: a change to it, asked again as one text.
                if hasReview { return work(lastSent + "\n" + CallWords.correctionLead(language) + words, now: now, replacing: true) }
                return work(words, now: now, replacing: false)
            default:
                return []
            }
        case .ninaSlow:
            guard case .working(false) = phase else { return [] }
            phase = .working(slow: true)
            return speaking == nil ? say(CallScript.line(.slow, language: language)) : []
        case .ninaAnswered(let readback):
            guard case .working = phase else { return [] }
            hasReview = true
            workingSince = nil
            phase = .review(confirming: false)
            confirmRetries = 0
            return say(readback, then: .confirm)
        case .ninaFoundNoFood:
            guard case .working = phase else { return [] }
            workingSince = nil
            phase = .listening(.meals)
            return say(CallScript.line(.notFood, language: language), then: .meals)
        case .ninaFailed(let problem):
            guard case .working = phase else { return [] }
            workingSince = nil
            return fail(problem)
        case .addTapped:
            guard hasReview, phase != .adding else { return [] }
            return add()
        case .cancelTapped:
            guard hasReview, phase != .adding else { return [] }
            var effects = silence()
            hasReview = false
            effects.append(.discardReview)
            phase = .listening(.meals)
            retries = 0
            return effects + say(CallScript.line(.cancelled, language: language), then: .meals)
        case .editTapped:
            guard hasReview, phase != .adding else { return [] }
            var effects = silence()
            phase = .editing
            effects.append(.editReview)
            return effects
        case .editClosed(let added):
            guard phase == .editing else { return [] }
            if added { return didAdd() }
            phase = .review(confirming: false)
            return []
        case .added:
            guard phase == .adding else { return [] }
            return didAdd()
        case .addFailed:
            guard phase == .adding else { return [] }
            return fail(.saveFailed)
        case .retryTapped:
            guard case .problem(let problem) = phase, problem.canTryAgain else { return [] }
            if problem == .saveFailed, hasReview { return add() }
            if !lastSent.isEmpty, problem != .nothingHeard { return work(lastSent, now: now, replacing: false) }
            retries = 0
            phase = .listening(.meals)
            return say(CallScript.line(.listen, language: language), then: .meals)
        case .endTapped:
            var effects = silence()
            if case .working = phase { effects.append(.cancelNina) }
            phase = .ended(.byPerson)
            effects += [.keepAwake(false), .end(.byPerson)]
            return effects
        case .voiceFailed:
            guard !usesSystemVoice else { return [] }
            usesSystemVoice = true
            guard let line = speaking else { return [.useSystemVoice] }
            return [.useSystemVoice, .speak(line)]
        case .questionAnswered(let line):
            guard let question else { return [] }
            self.question = nil
            if let line { return answered(line, then: question.then) }
            if let aiProblem {
                // Nothing in the diary answers it, and Ask Nina isn't set up.
                phase = .problem(aiProblem)
                return say(CallQuestion.needsAskNina(language))
            }
            // Ask Nina answers it: the check-in hands the question over and ends.
            var effects = silence()
            if case .working = phase { effects.append(.cancelNina) }
            phase = .ended(.toAskNina)
            effects += [.openAskNina(question.words), .keepAwake(false), .end(.toAskNina)]
            return effects
        case .tick:
            return tick(now: now)
        }
    }

    // MARK: Questions

    /// A question: the app looks for the answer in the diary (`.answerQuestion`); afterwards the
    /// check-in goes on with `then` – without AI the microphone stays off (Talk asks the next one).
    private mutating func ask(_ words: String, then purpose: Purpose) -> [Effect] {
        var effects = silence()
        question = (words, purpose)
        retries = 0
        effects.append(.answerQuestion(words))
        return effects
    }

    private mutating func answered(_ line: CallLine, then purpose: Purpose) -> [Effect] {
        if let aiProblem {
            phase = .problem(aiProblem)
            return say(line)
        }
        switch purpose {
        case .meals, .correction: phase = .listening(purpose)
        case .confirm: phase = .review(confirming: false)
        case .more: phase = .done
        }
        return say(line, then: purpose)
    }

    // MARK: Steps

    private mutating func begin(now: Date) -> [Effect] {
        guard let prepared else { return [] }
        var effects: [Effect] = [.keepAwake(true)]
        // A stale ring first: with everything logged, nothing else matters (not even a missing microphone).
        if !prepared.stillNeeded, answersARing {
            phase = .greeting
            effects += say(CallScript.line(.allDone, language: language), ending: .allDone)
            return effects
        }
        if let problem = prepared.problem {
            if problem == .noMicrophone || problem == .noSpeechRecognition { micProblem = problem }
            effects += fail(problem)
            return effects
        }
        phase = .greeting
        effects += say(prepared.opening, then: .meals)
        return effects
    }

    /// Nina says `line`; afterwards the microphone listens for `purpose` (nil: it stays off).
    private mutating func say(_ line: CallLine, then purpose: Purpose? = nil, ending: Ending? = nil) -> [Effect] {
        var effects = stopMic()
        if speaking != nil { effects.append(.stopSpeaking) }
        speaking = line
        afterSpeech = purpose
        endAfterSpeech = ending
        listenStarted = nil
        effects.append(.speak(line))
        return effects
    }

    private mutating func speechEnded(now: Date) -> [Effect] {
        guard speaking != nil else { return [] }
        speaking = nil
        if let ending = endAfterSpeech {
            endAfterSpeech = nil
            phase = .ended(ending)
            return [.keepAwake(false), .end(ending)]
        }
        guard let purpose = afterSpeech else { return [] }
        afterSpeech = nil
        // Only where listening still fits (a tap on Add while Nina read back moved on already).
        switch (phase, purpose) {
        case (.greeting, _), (.listening, _), (.done, .more), (.review(false), .confirm), (.review(true), .confirm):
            break
        default:
            return []
        }
        guard listensAfterSpeaking else {
            // The keyboard instead: the review waits for a tap, the rest for typed words.
            switch purpose {
            case .confirm: phase = .review(confirming: false)
            case .more: phase = .done
            case .meals, .correction: phase = .typing
            }
            return []
        }
        return startListening(purpose, now: now)
    }

    private mutating func startListening(_ purpose: Purpose, now: Date) -> [Effect] {
        transcript = ""
        lastHeard = nil
        listenStarted = now
        phase = purpose == .confirm ? .review(confirming: true) : .listening(purpose)
        micOn = true
        return [.listen(purpose)]
    }

    private mutating func heard(_ text: String, isFinal: Bool, now: Date) -> [Effect] {
        guard micOn else { return [] }
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if words != transcript {
            transcript = words
            lastHeard = now
        }
        guard !words.isEmpty else { return [] }
        let purpose: Purpose
        switch phase {
        case .listening(let listening): purpose = listening
        case .review(true): purpose = .confirm
        default: return []
        }
        if CallWords.endsTurn(words, language: language) { return endTurn(purpose, now: now) }
        if isFinal, purpose == .confirm, CallWords.answer(words, language: language) != .unclear {
            return endTurn(purpose, now: now)
        }
        return []
    }

    private mutating func tick(now: Date) -> [Effect] {
        guard let deadline = nextDeadline, now >= deadline else { return [] }
        switch phase {
        case .listening(let purpose):
            return endTurn(purpose, now: now)
        case .review(true):
            if transcript.isEmpty {
                // No answer: the microphone goes, the review waits for a tap. Never added on its own.
                phase = .review(confirming: false)
                listenStarted = nil
                return stopMic()
            }
            return endTurn(.confirm, now: now)
        case .working:
            workingSince = nil
            return [.cancelNina] + fail(.timedOut)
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
        if purpose != .confirm, CallQuestion.isQuestion(said) { return ask(said, then: purpose) }
        if let aiProblem {
            // Without AI: a question gets its answer above; anything else the line about AI again,
            // nothing said goes back to the problem quietly.
            guard CallWords.hasContent(said, language: language) else {
                phase = .problem(aiProblem)
                return stopMic()
            }
            if purpose == .confirm, CallQuestion.isQuestion(said) { return ask(said, then: purpose) }
            return fail(aiProblem)
        }
        switch purpose {
        case .meals, .correction:
            guard CallWords.hasContent(said, language: language) else {
                if retries == 0 {
                    // Once more: "tell me what you ate" – or, after a "no", "what should I change?".
                    retries += 1
                    phase = .listening(purpose)
                    return say(CallScript.line(purpose == .correction ? .askChange : .retry, language: language), then: purpose)
                }
                if purpose == .correction, hasReview {
                    // Still nothing after a "no": the microphone goes, the review waits for a tap.
                    phase = .review(confirming: false)
                    return stopMic()
                }
                return fail(.nothingHeard)
            }
            if purpose == .correction {
                return work(lastSent + "\n" + CallWords.correctionLead(language) + said, now: now, replacing: true)
            }
            return work(said, now: now, replacing: false)
        case .confirm:
            switch CallWords.answer(said, language: language) {
            case .yes:
                return add()
            case .no:
                phase = .listening(.correction)
                return say(CallScript.line(.askChange, language: language), then: .correction)
            case .change:
                // "No, the pizza was half" / "yes, and a coffee": Nina works it out again, as one text.
                let change = CallWords.withoutAnswerWords(said, language: language)
                return work(lastSent + "\n" + CallWords.correctionLead(language) + change, now: now, replacing: true)
            case .unclear:
                // "How many calories are left?" while the review waits: answered, the review stays.
                if CallQuestion.isQuestion(said) { return ask(said, then: .confirm) }
                if CallWords.hasContent(said, language: language) {
                    // More food or a change ("and a coffee"): asked again as one text.
                    return work(lastSent + "\n" + CallWords.correctionLead(language) + said, now: now, replacing: true)
                }
                if confirmRetries == 0 {
                    confirmRetries += 1
                    phase = .review(confirming: false)
                    return say(CallScript.line(.confirmAgain, language: language), then: .confirm)
                }
                // Still no answer: the microphone goes, the review waits for a tap.
                phase = .review(confirming: false)
                return stopMic()
            }
        case .more:
            switch CallWords.answer(said, language: language) {
            case .no:
                break
            case .yes:
                // "Yes" and nothing else: Nina listens for it. "Fine" or "great" here is all good: goodbye.
                guard CallWords.saysPlainYes(said, language: language) else { break }
                phase = .listening(.meals)
                return say(CallScript.line(.listen, language: language), then: .meals)
            case .change:
                return work(CallWords.withoutAnswerWords(said, language: language), now: now, replacing: false)
            case .unclear:
                if CallWords.hasContent(said, language: language) { return work(said, now: now, replacing: false) }
            }
            phase = .done
            return say(CallScript.line(.goodbye, language: language), ending: .finished)
        }
    }

    /// The words go to Nina; "One moment…" while she works.
    private mutating func work(_ words: String, now: Date, replacing: Bool) -> [Effect] {
        var effects = silence()
        if replacing, hasReview {
            effects.append(.discardReview)
            hasReview = false
        }
        lastSent = words
        phase = .working(slow: false)
        workingSince = now
        retries = 0
        effects.append(.sendToNina(words))
        effects += say(CallScript.line(.working, language: language))
        return effects
    }

    private mutating func add() -> [Effect] {
        var effects = silence()
        phase = .adding
        effects.append(.addReview)
        return effects
    }

    private mutating func didAdd() -> [Effect] {
        hasReview = false
        lastSent = ""
        phase = .done
        return say(CallScript.line(.done, language: language), then: .more)
    }

    private mutating func fail(_ problem: Problem) -> [Effect] {
        var effects = silence()
        if !problem.offersKeyboard { aiProblem = problem }
        phase = .problem(problem)
        effects += say(CallScript.problem(problem, language: language))
        return effects
    }

    private mutating func toKeyboard() -> [Effect] {
        switch phase {
        // Not before Start (a link's Start screen). Without AI the keyboard asks questions.
        case .ready, .ended, .adding, .working, .editing: return []
        default: break
        }
        var effects = silence()
        keyboardChosen = true
        // A review stays on screen (typed words change it); otherwise the keyboard takes the turn.
        phase = hasReview ? .review(confirming: false) : .typing
        effects.append(.showKeyboard)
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
