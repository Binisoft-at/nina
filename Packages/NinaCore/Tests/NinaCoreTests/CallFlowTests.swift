import Foundation
import Testing
@testable import NinaCore

/// Round 10: the check-in's state machine – turn-taking (the microphone is off whenever Nina
/// speaks), the Start screen after a link, a stale ring, every timeout, no microphone, no AI, a
/// rejected key, an ElevenLabs voice that fails, corrections, and that nothing is added without a
/// "yes" or a tap.
@Suite("Check-in flow")
struct CallFlowTests {
    /// Drives a flow like the app does and checks turn-taking on every step.
    struct Driver {
        var flow: CallFlow
        var now = Date(timeIntervalSince1970: 1_900_000_000)
        var listening = false
        var speaking: CallLine?
        var log: [CallFlow.Effect] = []

        init(_ origin: CallFlow.Origin, _ language: CallLanguage = .english) {
            flow = CallFlow(origin: origin, language: language)
        }

        @discardableResult
        mutating func send(_ event: CallFlow.Event, after seconds: Double = 0) -> [CallFlow.Effect] {
            now = now.addingTimeInterval(seconds)
            // The recognizer stopped by itself.
            if case .listenFailed = event { listening = false }
            let effects = flow.handle(event, now: now)
            for effect in effects {
                switch effect {
                case .speak(let line):
                    // Turn-taking: never speak into an open microphone.
                    #expect(!listening, "spoke while listening: \(line.caption)")
                    speaking = line
                case .stopSpeaking:
                    speaking = nil
                case .listen:
                    #expect(speaking == nil, "listened while speaking")
                    #expect(!listening, "listened twice")
                    listening = true
                case .stopListening:
                    #expect(listening, "stopped a microphone that wasn't on")
                    listening = false
                default:
                    break
                }
            }
            #expect(flow.isListening == listening)
            log += effects
            return effects
        }

        /// Nina finishes the line she is saying.
        @discardableResult
        mutating func spoken(after seconds: Double = 2) -> [CallFlow.Effect] {
            speaking = nil
            return send(.finishedSpeaking, after: seconds)
        }

        /// Ticks until `seconds` passed.
        @discardableResult
        mutating func wait(_ seconds: Double) -> [CallFlow.Effect] {
            send(.tick, after: seconds)
        }

        var added: Bool { log.contains(.addReview) }
        var sent: [String] { log.compactMap { if case .sendToNina(let text) = $0 { text } else { nil } } }
    }

    let opening = CallLine(.opening, "Hi, it's Nina. Lunch and dinner aren't logged yet. What did you have?", language: .english)
    let readback = CallLine(.readback, "Lunch: schnitzel. Dinner: pizza. That's 1,650 kcal. Shall I add it?", language: .english)

    /// Opened from Talk to Nina, ready to listen for meals.
    func listeningDriver(_ origin: CallFlow.Origin = .button) -> Driver {
        var driver = Driver(origin)
        driver.send(.appeared(opening: opening, stillNeeded: true, problem: nil))
        driver.spoken()
        return driver
    }

    /// The readback is on screen and Nina waits for "yes" or "no".
    func confirmingDriver() -> Driver {
        var driver = listeningDriver()
        driver.send(.heard("Lunch a schnitzel, dinner a pizza", isFinal: false), after: 1)
        driver.wait(2)
        driver.spoken()
        driver.send(.ninaAnswered(readback: readback), after: 3)
        driver.spoken(after: 6)
        return driver
    }

    // MARK: Starting

    @Test func aLinkAloneNeverStartsTheMicrophone() {
        var driver = Driver(.link)
        #expect(driver.send(.appeared(opening: opening, stillNeeded: true, problem: nil)).isEmpty)
        #expect(driver.flow.waitsForStart)
        // Nothing the recognizer or the clock does starts it either.
        driver.send(.heard("yes", isFinal: true), after: 1)
        driver.wait(30)
        driver.send(.finishedSpeaking)
        #expect(!driver.log.contains(.listen(.meals)))
        #expect(driver.flow.phase == .ready)
        // Only Start does.
        #expect(driver.send(.startTapped) == [.keepAwake(true), .speak(opening)])
        #expect(driver.spoken() == [.listen(.meals)])
        #expect(CallFlow.Origin.link.startsAtOnce == false)
        #expect(CallFlow.Origin.notification.startsAtOnce && CallFlow.Origin.button.startsAtOnce)
    }

    @Test func aStaleRingSaysAllDone() {
        var driver = Driver(.notification)
        let effects = driver.send(.appeared(opening: opening, stillNeeded: false, problem: nil))
        #expect(effects == [.keepAwake(true), .speak(CallScript.line(.allDone, language: .english))])
        #expect(driver.spoken() == [.keepAwake(false), .end(.allDone)])
        #expect(driver.flow.phase == .ended(.allDone))
        #expect(!driver.log.contains { if case .listen = $0 { true } else { false } })
        #expect(driver.send(.startTapped).isEmpty)
        // Asked for by hand, Nina talks anyway ("Anything to add?").
        var button = Driver(.button)
        #expect(button.send(.appeared(opening: opening, stillNeeded: false, problem: nil)) == [.keepAwake(true), .speak(opening)])
    }

    // MARK: A whole check-in

    @Test func theWholeCheckIn() {
        var driver = listeningDriver()
        #expect(driver.flow.phase == .listening(.meals))
        driver.send(.heard("Breakfast two eggs", isFinal: false), after: 1)
        // People pause between meals: 1 s isn't the end of the turn.
        #expect(driver.wait(1).isEmpty)
        driver.send(.heard("Breakfast two eggs and for lunch a schnitzel, that's all", isFinal: false), after: 0.5)
        // "That's all" ends the turn at once and doesn't go to Nina.
        #expect(driver.sent == ["Breakfast two eggs and for lunch a schnitzel"])
        #expect(driver.flow.phase == .working(slow: false))
        #expect(driver.speaking == CallScript.line(.working, language: .english))
        driver.spoken()
        driver.send(.ninaSlow, after: 13)
        #expect(driver.speaking == CallScript.line(.slow, language: .english))
        driver.spoken()
        driver.send(.ninaAnswered(readback: readback), after: 3)
        #expect(driver.flow.hasReview)
        #expect(driver.flow.phase == .review(confirming: false))
        #expect(driver.spoken(after: 6) == [.listen(.confirm)])
        #expect(!driver.added)
        driver.send(.heard("Yes, please", isFinal: true), after: 1)
        #expect(driver.added)
        #expect(driver.flow.phase == .adding)
        driver.send(.added, after: 0.3)
        #expect(driver.speaking == CallScript.line(.done, language: .english))
        #expect(driver.spoken() == [.listen(.more)])
        // Nothing more: goodbye.
        driver.wait(CallFlow.Timing.moreWait)
        #expect(driver.speaking == CallScript.line(.goodbye, language: .english))
        #expect(driver.spoken() == [.keepAwake(false), .end(.finished)])
        #expect(driver.flow.isOver)
        #expect(driver.send(.heard("hello", isFinal: true)).isEmpty)
    }

    @Test func aTapStopsNinaAndTheTurnMovesOn() {
        var driver = Driver(.button)
        driver.send(.appeared(opening: opening, stillNeeded: true, problem: nil))
        #expect(driver.send(.tapped, after: 1) == [.stopSpeaking, .listen(.meals)])
        #expect(driver.send(.tapped, after: 1).isEmpty)
        // Done ends the turn by hand.
        driver.send(.heard("a pizza", isFinal: false), after: 1)
        driver.send(.doneTapped, after: 0.2)
        #expect(driver.sent == ["a pizza"])
    }

    // MARK: Timeouts

    @Test func silenceAsksOnceThenGivesUp() {
        var driver = listeningDriver()
        #expect(driver.wait(CallFlow.Timing.silenceBeforeSpeech - 1).isEmpty)
        driver.wait(1)
        #expect(driver.speaking == CallScript.line(.retry, language: .english))
        driver.spoken()
        driver.wait(CallFlow.Timing.silenceBeforeSpeech)
        #expect(driver.flow.phase == .problem(.nothingHeard))
        #expect(driver.speaking == CallScript.problem(.nothingHeard, language: .english))
        #expect(driver.sent.isEmpty)
        // Try Again listens again.
        driver.spoken()
        driver.send(.retryTapped)
        #expect(driver.spoken() == [.listen(.meals)])
    }

    @Test func fillerAloneIsNoAnswer() {
        var driver = listeningDriver()
        driver.send(.heard("Um… äh", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfTurn)
        #expect(driver.sent.isEmpty)
        #expect(driver.speaking == CallScript.line(.retry, language: .english))
    }

    @Test func theLongestTurnEnds() {
        var driver = listeningDriver()
        var words = "a pizza"
        for second in 1...Int(CallFlow.Timing.longestTurn) - 1 {
            words += " and \(second) olives"
            driver.send(.heard(words, isFinal: false), after: 1)
            driver.wait(0)
        }
        #expect(driver.sent.isEmpty)
        driver.wait(1)
        #expect(driver.sent.count == 1)
    }

    @Test func ninaTakingTooLong() {
        var driver = listeningDriver()
        driver.send(.heard("a pizza", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfTurn)
        driver.spoken(after: 0)
        #expect(driver.wait(CallFlow.Timing.ninaFailsafe - 1).isEmpty)
        let effects = driver.wait(1)
        #expect(effects.first == .cancelNina)
        #expect(driver.flow.phase == .problem(.timedOut))
        // Try Again sends the same words again (no new talking needed).
        driver.spoken()
        driver.send(.retryTapped)
        #expect(driver.sent == ["a pizza", "a pizza"])
        #expect(driver.flow.phase == .working(slow: false))
    }

    @Test func noAnswerToTheReadbackNeverAdds() {
        var driver = confirmingDriver()
        #expect(driver.flow.phase == .review(confirming: true))
        driver.wait(CallFlow.Timing.confirmWait)
        #expect(driver.flow.phase == .review(confirming: false))
        #expect(!driver.listening)
        #expect(!driver.added)
        // An hour later it still waits for a tap.
        driver.wait(3_600)
        #expect(!driver.added)
        driver.send(.addTapped)
        #expect(driver.added)
    }

    @Test func anUnclearAnswerIsAskedAgainOnce() {
        var driver = confirmingDriver()
        driver.send(.heard("hmm", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfAnswer)
        #expect(driver.speaking == CallScript.line(.confirmAgain, language: .english))
        driver.spoken()
        driver.send(.heard("hm", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfAnswer)
        #expect(driver.flow.phase == .review(confirming: false))
        #expect(!driver.listening && !driver.added)
    }

    // MARK: Changes

    @Test func noWithAChangeAsksNinaAgain() {
        var driver = confirmingDriver()
        driver.send(.heard("No, the pizza was only half", isFinal: true), after: 1)
        #expect(driver.log.contains(.discardReview))
        #expect(driver.sent.last == "Lunch a schnitzel, dinner a pizza\nCorrection: the pizza was only half")
        #expect(!driver.flow.hasReview)
        #expect(!driver.added)
    }

    @Test func aPlainNoAsksWhatToChange() {
        var driver = confirmingDriver()
        driver.send(.heard("Nope", isFinal: true), after: 1)
        #expect(driver.speaking == CallScript.line(.askChange, language: .english))
        #expect(driver.spoken() == [.listen(.correction)])
        driver.send(.heard("The schnitzel was a small one", isFinal: false), after: 1)
        driver.wait(CallFlow.Timing.endOfTurn)
        #expect(driver.sent.last == "Lunch a schnitzel, dinner a pizza\nCorrection: The schnitzel was a small one")
        #expect(driver.log.contains(.discardReview))
    }

    @Test func cancelAndEditAndEnd() {
        var driver = confirmingDriver()
        driver.send(.editTapped)
        #expect(driver.log.contains(.editReview))
        #expect(driver.flow.phase == .editing)
        #expect(!driver.listening)
        // Added in the review's own sheet.
        driver.send(.editClosed(added: true), after: 20)
        #expect(driver.speaking == CallScript.line(.done, language: .english))
        // Cancel drops a review and listens again.
        var other = confirmingDriver()
        other.send(.cancelTapped)
        #expect(other.log.contains(.discardReview))
        #expect(other.speaking == CallScript.line(.cancelled, language: .english))
        // End while Nina works cancels her and keeps nothing running.
        var working = listeningDriver()
        working.send(.heard("a pizza", isFinal: true), after: 1)
        working.wait(CallFlow.Timing.endOfTurn)
        let ended = working.send(.endTapped)
        #expect(ended.contains(.cancelNina))
        #expect(ended.suffix(2) == [.keepAwake(false), .end(.byPerson)])
        #expect(working.speaking == nil && !working.listening)
        #expect(working.send(.ninaAnswered(readback: readback)).isEmpty)
    }

    @Test func aSaveThatFailsCanBeTriedAgain() {
        var driver = confirmingDriver()
        driver.send(.heard("Yes", isFinal: true), after: 1)
        driver.send(.addFailed)
        #expect(driver.flow.phase == .problem(.saveFailed))
        driver.spoken()
        driver.send(.retryTapped)
        #expect(driver.log.filter { $0 == .addReview }.count == 2)
    }

    // MARK: What stands in the way

    @Test func noMicrophoneOffersTheKeyboard() {
        var driver = Driver(.notification)
        driver.send(.appeared(opening: opening, stillNeeded: true, problem: .noMicrophone))
        #expect(driver.flow.phase == .problem(.noMicrophone))
        #expect(driver.speaking == CallScript.problem(.noMicrophone, language: .english))
        driver.spoken()
        #expect(!driver.log.contains { if case .listen = $0 { true } else { false } })
        #expect(CallFlow.Problem.noMicrophone.opensSettings && !CallFlow.Problem.noMicrophone.canTryAgain)
        #expect(driver.send(.retryTapped).isEmpty)
        #expect(driver.send(.keyboardTapped) == [.showKeyboard])
        driver.send(.typed("2 eggs and a toast"))
        #expect(driver.sent == ["2 eggs and a toast"])
        // Nina still reads back, but the microphone stays off: the review waits for a tap.
        driver.spoken()
        driver.send(.ninaAnswered(readback: readback), after: 3)
        #expect(driver.spoken() == [])
        #expect(driver.flow.phase == .review(confirming: false))
        #expect(!driver.flow.listensAfterSpeaking)
        #expect(driver.send(.talkTapped).isEmpty)
        driver.send(.addTapped)
        #expect(driver.added)
    }

    @Test func theKeyboardAndBackToTalking() {
        var driver = listeningDriver()
        #expect(driver.send(.keyboardTapped, after: 1) == [.stopListening, .showKeyboard])
        #expect(driver.flow.phase == .typing)
        driver.send(.typed("a pizza"), after: 5)
        driver.spoken()
        driver.send(.ninaAnswered(readback: readback), after: 3)
        #expect(driver.spoken() == [])
        #expect(driver.flow.phase == .review(confirming: false))
        // Typed while the review waits: a change to it.
        driver.send(.typed("only half of it"), after: 4)
        #expect(driver.sent.last == "a pizza\nCorrection: only half of it")
        driver.spoken()
        driver.send(.ninaAnswered(readback: readback), after: 3)
        driver.spoken()
        // Talk: the microphone listens for the answer again.
        #expect(driver.send(.talkTapped) == [.listen(.confirm)])
        #expect(driver.flow.phase == .review(confirming: true))
        driver.send(.heard("yes", isFinal: true), after: 1)
        #expect(driver.added)
    }

    @Test func theRecognizerStoppingByItself() {
        var driver = listeningDriver()
        driver.send(.listenFailed(.noMicrophone), after: 2)
        #expect(driver.flow.phase == .problem(.noMicrophone))
        #expect(!driver.flow.isListening)
        #expect(driver.speaking == CallScript.problem(.noMicrophone, language: .english))
        #expect(driver.send(.talkTapped).isEmpty)
        // Not listening: nothing to fail.
        var idle = Driver(.link)
        #expect(idle.send(.listenFailed(.noSpeechRecognition)).isEmpty)
    }

    @Test func noSpeechRecognitionNoAIAndARejectedKey() {
        for problem in [CallFlow.Problem.noSpeechRecognition, .aiNotReady] {
            var driver = Driver(.button)
            driver.send(.appeared(opening: opening, stillNeeded: true, problem: problem))
            #expect(driver.flow.phase == .problem(problem))
            #expect(driver.sent.isEmpty && !driver.listening)
            #expect(problem.opensSettings)
        }
        var driver = listeningDriver()
        driver.send(.heard("a pizza", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfTurn)
        driver.send(.ninaFailed(.keyRejected), after: 2)
        #expect(driver.flow.phase == .problem(.keyRejected))
        #expect(driver.speaking == CallScript.problem(.keyRejected, language: .english))
        #expect(!CallFlow.Problem.keyRejected.canTryAgain)
        // Offline can be tried again with the same words.
        var offline = listeningDriver()
        offline.send(.heard("a pizza", isFinal: true), after: 1)
        offline.wait(CallFlow.Timing.endOfTurn)
        offline.send(.ninaFailed(.offline), after: 2)
        offline.spoken()
        offline.send(.retryTapped)
        #expect(offline.sent == ["a pizza", "a pizza"])
    }

    @Test func noFoodHeardListensAgain() {
        var driver = listeningDriver()
        driver.send(.heard("What's the weather like", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfTurn)
        driver.send(.ninaFoundNoFood, after: 2)
        #expect(driver.speaking == CallScript.line(.notFood, language: .english))
        #expect(driver.spoken() == [.listen(.meals)])
    }

    @Test func elevenLabsFailingSwitchesToTheDevicesVoice() {
        var driver = Driver(.button)
        driver.send(.appeared(opening: opening, stillNeeded: true, problem: nil))
        let effects = driver.send(.voiceFailed, after: 1)
        #expect(effects == [.useSystemVoice, .speak(opening)])
        #expect(driver.flow.usesSystemVoice)
        // Once is enough: the rest of the check-in uses the device's voice.
        #expect(driver.send(.voiceFailed).isEmpty)
        #expect(driver.spoken() == [.listen(.meals)])
        let quiet = CallFlow(origin: .button, language: .german, usesSystemVoice: true)
        #expect(quiet.usesSystemVoice)
    }

    @Test func moreAfterAdding() {
        var driver = confirmingDriver()
        driver.send(.heard("yes", isFinal: true), after: 1)
        driver.send(.added)
        driver.spoken()
        driver.send(.heard("Yes, a coffee with milk", isFinal: true), after: 1)
        driver.wait(CallFlow.Timing.endOfAnswer)
        #expect(driver.sent.last == "a coffee with milk")
        // "No, thanks": goodbye.
        var done = confirmingDriver()
        done.send(.heard("yes", isFinal: true), after: 1)
        done.send(.added)
        done.spoken()
        done.send(.heard("No thanks", isFinal: true), after: 1)
        done.wait(CallFlow.Timing.endOfAnswer)
        #expect(done.speaking == CallScript.line(.goodbye, language: .english))
    }

    @Test func germanCheckIn() {
        var driver = Driver(.button, .german)
        let line = CallLine(.opening, "Hallo, hier ist Nina. Was hattest du?", language: .german)
        driver.send(.appeared(opening: line, stillNeeded: true, problem: nil))
        driver.spoken()
        driver.send(.heard("Zum Frühstück zwei Eier, das war's", isFinal: false), after: 1)
        #expect(driver.sent == ["Zum Frühstück zwei Eier"])
        #expect(driver.speaking == CallScript.line(.working, language: .german))
    }

    // MARK: The words Nina understands herself

    @Test func yesNoAndChanges() {
        let en = CallLanguage.english
        let de = CallLanguage.german
        #expect(CallWords.answer("yes", language: en) == .yes)
        #expect(CallWords.answer("Yeah, sure.", language: en) == .yes)
        #expect(CallWords.answer("Okay, go ahead", language: en) == .yes)
        #expect(CallWords.answer("no", language: en) == .no)
        #expect(CallWords.answer("Nope.", language: en) == .no)
        #expect(CallWords.answer("No, the pizza was half", language: en) == .change)
        #expect(CallWords.answer("Yes, and a coffee", language: en) == .change)
        #expect(CallWords.answer("a burger with no cheese", language: en) == .unclear)
        #expect(CallWords.answer("hmm", language: en) == .unclear)
        #expect(CallWords.answer("", language: en) == .unclear)
        #expect(CallWords.answer("Ja, passt", language: de) == .yes)
        #expect(CallWords.answer("Genau", language: de) == .yes)
        #expect(CallWords.answer("Passt so", language: de) == .yes)
        #expect(CallWords.answer("Nein", language: de) == .no)
        #expect(CallWords.answer("Nein, die Pizza war nur halb", language: de) == .change)
        #expect(CallWords.answer("okay", language: de) == .yes)
        #expect(CallWords.answer("Das passt nicht", language: de) == .no)
        #expect(CallWords.answer("Stimmt nicht ganz", language: de) == .no)
        #expect(CallWords.withoutAnswerWords("No, but the pizza was half", language: en) == "the pizza was half")
        #expect(CallWords.withoutAnswerWords("Nein, aber die Pizza war halb", language: de) == "die Pizza war halb")
    }

    @Test func endingsAndFiller() {
        let en = CallLanguage.english
        let de = CallLanguage.german
        #expect(CallWords.endsTurn("Two eggs, that's all.", language: en))
        #expect(CallWords.endsTurn("two eggs that’s it", language: en))
        #expect(CallWords.endsTurn("Zwei Eier, das war's", language: de))
        #expect(CallWords.endsTurn("zwei Eier das wars", language: de))
        #expect(!CallWords.endsTurn("A steak, well done", language: en))
        #expect(!CallWords.endsTurn("That's all I had for breakfast and then a pizza", language: en))
        #expect(CallWords.withoutEnding("Two eggs, that's all.", language: en) == "Two eggs")
        #expect(CallWords.withoutEnding("Zwei Eier – das war's!", language: de) == "Zwei Eier")
        #expect(CallWords.withoutEnding("A steak, well done", language: en) == "A steak, well done")
        #expect(!CallWords.hasContent("um, uh, okay", language: en))
        #expect(!CallWords.hasContent("Äh… ja", language: de))
        #expect(CallWords.hasContent("2 eggs", language: en))
        #expect(CallWords.hasContent("Semmel", language: de))
    }

    @Test func recognitionHintsAreShortAndUnique() {
        let hints = CallWords.recognitionHints(own: ["Topfengolatsche", "Overnight oats", "overnight Oats", ""],
                                               recent: ["Verlängerter", "A very long name of a food with many many words"],
                                               limit: 3)
        #expect(hints == ["Topfengolatsche", "Overnight oats", "Verlängerter"])
        let many = CallWords.recognitionHints(own: (0..<300).map { "Food \($0)" }, recent: [])
        #expect(many.count == CallWords.hintLimit)
    }
}
