import Foundation

// Round 10 ("Nina calls you"): the check-in's parts – how it was opened, what stands in the way,
// its phases, the events the app sends and the effects it carries out, and its timings
// (CallFlow.swift has the state machine itself).

extension CallFlow {
    /// How the check-in was opened.
    public enum Origin: String, Sendable, CaseIterable {
        /// nina://call from Shortcuts, a widget, another app or a tap on the check-in notification
        /// itself: the Start screen waits for a tap.
        case link
        /// The check-in notification's Talk to Nina.
        case notification
        /// Talk to Nina in the app (Today's bar, the buddy's menu).
        case button

        /// The person asked for the check-in right here (a link may come from anywhere).
        public var startsAtOnce: Bool { self != .link }
    }

    /// What stands in the way – each with what helps.
    public enum Problem: String, Sendable, CaseIterable {
        case noMicrophone, noSpeechRecognition, aiNotReady, offline, timedOut, nothingHeard, couldntWorkOut
        case keyRejected, busy, saveFailed

        /// The screen's line (English, like every label).
        public var title: String {
            switch self {
            case .noMicrophone: "Nina can't use the microphone"
            case .noSpeechRecognition: "Speech recognition isn't available"
            case .aiNotReady: "Set up AI to talk to Nina"
            case .offline: "No connection"
            case .timedOut: "Nina took too long"
            case .nothingHeard: "Nina didn't hear anything"
            case .couldntWorkOut: "Nina couldn't work that out"
            case .keyRejected: "Nina's key was rejected or has no credit left"
            case .busy: "Nina is busy right now"
            case .saveFailed: "Couldn't save – nothing was added"
            }
        }

        /// Try Again makes sense (the same words go to Nina again, or Nina listens again).
        public var canTryAgain: Bool {
            switch self {
            case .offline, .timedOut, .nothingHeard, .couldntWorkOut, .busy, .saveFailed: true
            case .noMicrophone, .noSpeechRecognition, .aiNotReady, .keyRejected: false
            }
        }

        /// Settings (iOS Settings for the microphone, Settings → AI for the key) fixes it.
        public var opensSettings: Bool {
            switch self {
            case .noMicrophone, .noSpeechRecognition, .aiNotReady, .keyRejected: true
            default: false
            }
        }

        /// Typing works instead. Not without AI or with a rejected key: typed food needs Nina too
        /// (the screen offers Settings → AI, and Log Food logs what the library finds) – questions
        /// about the day still get their answer from the diary, typed or said (Build 85).
        public var offersKeyboard: Bool {
            switch self {
            case .aiNotReady, .keyRejected: false
            default: true
            }
        }
    }

    /// What the microphone is listening for.
    public enum Purpose: String, Sendable {
        /// What was eaten (the first turn, after "tell me again").
        case meals
        /// "Yes" or "no" after the readback.
        case confirm
        /// What to change after a "no".
        case correction
        /// "Anything else?" after adding.
        case more
    }

    public enum Ending: String, Sendable {
        /// The person ended it (End).
        case byPerson
        /// Goodbye after adding (or nothing more to add).
        case finished
        /// A stale check-in: everything was logged meanwhile.
        case allDone
        /// Build 85: a question the diary can't answer went to Ask Nina (`Effect.openAskNina`).
        case toAskNina
    }

    public enum Phase: Equatable, Sendable {
        /// The Start screen (a link) or the moment before the first line.
        case ready
        /// Nina's opening.
        case greeting
        case listening(Purpose)
        /// The keyboard instead of the microphone.
        case typing
        /// Nina works out the meals.
        case working(slow: Bool)
        /// The review is on screen; `confirming`: the microphone waits for "yes" or "no".
        case review(confirming: Bool)
        /// The review is open for editing (its own sheet); the microphone is off.
        case editing
        case adding
        /// Added: "Anything else?"
        case done
        case problem(Problem)
        case ended(Ending)
    }

    public enum Effect: Equatable, Sendable {
        case speak(CallLine)
        case stopSpeaking
        /// Start the recognizer (the app picks the locale from `CallLanguage`).
        case listen(Purpose)
        case stopListening
        /// The words go to Nina (one quick-log request, `LogEntryPoint.call`).
        case sendToNina(String)
        case cancelNina
        /// Add the review as it is (one batch, one Undo).
        case addReview
        /// Drop the review (a "no" with a correction asks Nina again).
        case discardReview
        /// Open the review for editing.
        case editReview
        /// ElevenLabs failed: the device's voice speaks from now on.
        case useSystemVoice
        case showKeyboard
        /// Keep the screen awake while the check-in runs.
        case keepAwake(Bool)
        case end(Ending)
        /// Build 85: a question – the app answers it from the diary (`CallQuestion.answer`) and
        /// sends `.questionAnswered`.
        case answerQuestion(String)
        /// The question goes to Ask Nina once the check-in has closed (it ends right after).
        case openAskNina(String)
    }

    public enum Event: Equatable, Sendable {
        /// The screen appeared, with what the app checked: the opening (`CallScript.opening`),
        /// whether the check-in is still needed (`CallPlan.stillNeeded`) and the first problem
        /// (no microphone, no speech recognition, no AI) – nil when everything is ready.
        case appeared(opening: CallLine, stillNeeded: Bool, problem: Problem?)
        /// Start on the Start screen.
        case startTapped
        /// Nina's line ended.
        case finishedSpeaking
        /// A tap anywhere: Nina stops speaking.
        case tapped
        /// The recognizer's text so far (the whole turn), final or not yet.
        case heard(String, isFinal: Bool)
        /// Done while listening.
        case doneTapped
        case keyboardTapped
        /// Talk on the keyboard screen: back to the microphone.
        case talkTapped
        /// The recognizer stopped by itself (permission taken away, audio taken by a phone call).
        case listenFailed(Problem)
        case typed(String)
        case ninaSlow
        /// Nina's answer is checked and waits as a review; `readback`: `CallScript.readback`.
        case ninaAnswered(readback: CallLine)
        /// Nina found no food in the words.
        case ninaFoundNoFood
        case ninaFailed(Problem)
        case addTapped
        case cancelTapped
        case editTapped
        /// The review's own sheet closed: `added` when it added the meals there.
        case editClosed(added: Bool)
        /// The batch was saved (`QuickLog.add`).
        case added
        case addFailed
        case retryTapped
        case endTapped
        /// ElevenLabs didn't answer or refused: the current line again with the device's voice.
        case voiceFailed
        /// The clock (the app ticks about twice a second while listening or working).
        case tick
        /// The answer to `.answerQuestion` from the diary; nil when only Ask Nina can answer it.
        case questionAnswered(CallLine?)
    }

    /// Seconds.
    public enum Timing {
        /// No word at all this long after listening starts: Nina asks again (once), then gives up.
        public static let silenceBeforeSpeech: Double = 8
        /// The turn ends this long after the last new word (meals: people pause between them).
        public static let endOfTurn: Double = 1.8
        /// The same for "yes" or "no".
        public static let endOfAnswer: Double = 1.2
        /// The longest turn.
        public static let longestTurn: Double = 90
        /// "Yes or no?" waits this long, then the microphone stops and the review waits for a tap.
        public static let confirmWait: Double = 10
        /// "Anything else?" waits this long, then goodbye.
        public static let moreWait: Double = 7
        /// Past this the flow stops waiting for Nina itself (QuickLog gives up a little earlier).
        public static let ninaFailsafe: Double = 50
    }
}
