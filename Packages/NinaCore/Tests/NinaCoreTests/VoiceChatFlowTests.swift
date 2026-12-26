import Foundation
import Testing
@testable import NinaCore

/// Build 85: Ask Nina's voice mode – the hands-free loop (listen → send on a pause → Nina's answer
/// read out → listen again), turn-taking, the check-in's opening, a preview that only a spoken
/// "yes" or a tap saves, and every way it ends.
@Suite("Ask Nina voice mode")
struct VoiceChatFlowTests {
    struct Driver {
        var flow: VoiceChatFlow
        var now = Date(timeIntervalSince1970: 1_900_000_000)
        var listening = false
        var speaking: CallLine?
        var log: [VoiceChatFlow.Effect] = []

        init(_ language: CallLanguage = .english) {
            flow = VoiceChatFlow(language: language)
        }

        @discardableResult
        mutating func send(_ event: VoiceChatFlow.Event, after seconds: Double = 0) -> [VoiceChatFlow.Effect] {
            now = now.addingTimeInterval(seconds)
            if case .listenFailed = event { listening = false }
            let effects = flow.handle(event, now: now)
            for effect in effects {
                switch effect {
                case .speak(let line):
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

        @discardableResult
        mutating func spoken(after seconds: Double = 2) -> [VoiceChatFlow.Effect] {
            speaking = nil
            return send(.finishedSpeaking, after: seconds)
        }

        @discardableResult
        mutating func wait(_ seconds: Double) -> [VoiceChatFlow.Effect] {
            send(.tick, after: seconds)
        }

        /// Says `words` and pauses until the turn ends.
        mutating func say(_ words: String) {
            send(.heard(words, isFinal: false), after: 1)
            wait(VoiceChatFlow.Timing.endOfTurn)
        }

        var sent: [String] { log.compactMap { if case .send(let text) = $0 { text } else { nil } } }
        var confirmed: [String] { log.compactMap { if case .confirm(let id) = $0 { id } else { nil } } }
        var declined: [String] { log.compactMap { if case .decline(let id) = $0 { id } else { nil } } }
        var ending: VoiceChatFlow.Ending? {
            log.last.flatMap { if case .end(let ending) = $0 { ending } else { nil } }
        }
    }

    let opening = CallLine(.opening, "Hi, it's Nina. Dinner isn't logged yet. 820 kcal left. What did you have?", language: .english)

    @Test func theHandsFreeLoop() {
        var driver = Driver()
        #expect(driver.send(.micTapped) == [.keepAwake(true), .listen])
        #expect(driver.flow.phase == .listening(.message) && VoiceChatScript.status(driver.flow) == "Listening…")
        driver.send(.heard("How many calories", isFinal: false), after: 1)
        #expect(driver.flow.transcript == "How many calories")
        // A short pause between words doesn't send yet.
        #expect(driver.wait(1).isEmpty)
        driver.send(.heard("How many calories do I have left?", isFinal: false), after: 0.5)
        driver.wait(VoiceChatFlow.Timing.endOfTurn)
        #expect(driver.sent == ["How many calories do I have left?"])
        #expect(driver.flow.phase == .waiting && !driver.listening)
        // The answer is read out, then Nina listens again.
        driver.send(.requestStarted)
        driver.send(.answered(reply: "You have 743 kcal left today.", proposal: nil), after: 3)
        #expect(driver.speaking?.caption == "You have 743 kcal left today.")
        #expect(driver.speaking?.spoken == "You have 743 calories left today.")
        driver.spoken()
        #expect(driver.flow.phase == .listening(.message))
        // Nothing more: after a while voice mode ends quietly.
        #expect(driver.wait(VoiceChatFlow.Timing.silence - 1).isEmpty)
        driver.wait(1)
        #expect(driver.ending == .silence && driver.flow.phase == .off)
        #expect(driver.log.suffix(3) == [.stopListening, .keepAwake(false), .end(.silence)])
    }

    @Test func aCheckInStartsWithItsOpening() {
        var driver = Driver()
        driver.send(.start(opening: opening, listens: true))
        #expect(driver.speaking == opening && !driver.listening)
        driver.spoken()
        #expect(driver.listening)
        driver.say("Dinner was a pizza, that's all")
        // "That's all" ends the turn and isn't sent.
        #expect(driver.sent == ["Dinner was a pizza"])
        // A stale ring: all is logged – Nina says so and voice mode ends after it.
        var stale = Driver()
        let allDone = CallScript.line(.allDone, language: .english)
        stale.send(.start(opening: allDone, listens: false))
        stale.spoken()
        #expect(stale.ending == .finished && !stale.listening)
    }

    @Test func aLinkWaitsForTheTap() {
        var driver = Driver()
        #expect(driver.send(.prepare(opening: opening)).isEmpty)
        #expect(driver.flow.phase == .ready && !driver.flow.isOn && !driver.listening)
        #expect(driver.wait(60).isEmpty)
        // The tap: Nina says the opening first, then listens.
        driver.send(.micTapped)
        #expect(driver.speaking == opening)
        driver.spoken()
        #expect(driver.listening && driver.flow.pendingOpening == nil)
    }

    @Test func aPreviewNeedsAYes() {
        var driver = Driver()
        driver.send(.micTapped)
        driver.say("Two eggs and a toast for breakfast")
        driver.send(.answered(reply: "Here's breakfast – 380 kcal.", proposal: "toolu_1"), after: 3)
        #expect(driver.speaking?.caption == "Here's breakfast – 380 kcal. Shall I add these?")
        #expect(driver.flow.confirming == "toolu_1")
        driver.spoken()
        #expect(driver.flow.phase == .listening(.confirm("toolu_1")))
        #expect(VoiceChatScript.status(driver.flow) == "Say yes to add them – or tap Confirm")
        // A final "yes" ends the turn at once.
        driver.send(.heard("Yes please", isFinal: true), after: 1)
        #expect(driver.confirmed == ["toolu_1"] && driver.flow.phase == .waiting)
        driver.send(.confirmed(saved: true))
        #expect(driver.speaking == CallScript.line(.done, language: .english))
        driver.spoken()
        #expect(driver.flow.phase == .listening(.message))
        // German: "ja" confirms too.
        var german = Driver(.german)
        german.send(.micTapped)
        german.say("Zwei Eier zum Frühstück")
        german.send(.answered(reply: "Frühstück: 2 Eier.", proposal: "toolu_2"), after: 3)
        #expect(german.speaking?.caption == "Frühstück: 2 Eier. Soll ich das eintragen?")
        german.spoken()
        german.send(.heard("Ja", isFinal: true), after: 1)
        #expect(german.confirmed == ["toolu_2"])
    }

    @Test func noDeclinesAndAChangeGoesToNina() {
        var driver = Driver()
        driver.send(.micTapped)
        driver.say("A pizza")
        driver.send(.answered(reply: "", proposal: "p1"), after: 3)
        #expect(driver.speaking?.caption == "Shall I add these?")
        driver.spoken()
        driver.send(.heard("No", isFinal: true), after: 1)
        #expect(driver.declined == ["p1"] && driver.confirmed.isEmpty)
        #expect(driver.speaking?.caption == "Okay, I didn't add anything – what should I change?")
        driver.spoken()
        #expect(driver.flow.phase == .listening(.message))
        // "No, it was only half": declined, and the words go to Nina as they were said.
        var change = Driver()
        change.send(.micTapped)
        change.say("A pizza")
        change.send(.answered(reply: "Pizza, 800 kcal.", proposal: "p2"), after: 3)
        change.spoken()
        change.send(.heard("No, the pizza was only half", isFinal: false), after: 1)
        change.wait(VoiceChatFlow.Timing.endOfAnswer)
        #expect(change.declined == ["p2"] && change.confirmed.isEmpty)
        #expect(change.sent == ["A pizza", "No, the pizza was only half"])
    }

    @Test func silenceNeverConfirms() {
        var driver = Driver()
        driver.send(.micTapped)
        driver.say("A pizza")
        driver.send(.answered(reply: "Pizza.", proposal: "p1"), after: 3)
        driver.spoken()
        // "Um" alone: asked once more, then the card waits for a tap.
        driver.send(.heard("Um", isFinal: false), after: 1)
        driver.wait(VoiceChatFlow.Timing.endOfAnswer)
        #expect(driver.speaking?.caption == "Shall I add these? Say yes or no – or tap Confirm.")
        driver.spoken()
        driver.wait(VoiceChatFlow.Timing.confirmWait)
        #expect(driver.ending == .silence)
        #expect(driver.confirmed.isEmpty && driver.declined.isEmpty)
        // A tap on Confirm while Nina listens for yes: she listens for the next message instead.
        var tapped = Driver()
        tapped.send(.micTapped)
        tapped.say("A pizza")
        tapped.send(.answered(reply: "Pizza.", proposal: "p3"), after: 3)
        tapped.spoken()
        tapped.send(.proposalSettled)
        #expect(tapped.flow.phase == .listening(.message) && tapped.confirmed.isEmpty)
    }

    @Test func tapsTypingAndInterruptions() {
        // The mic while Nina speaks: she stops and listens.
        var driver = Driver()
        driver.send(.start(opening: opening, listens: true))
        driver.send(.micTapped, after: 1)
        #expect(driver.speaking == nil && driver.listening)
        // The mic while listening with words: sent now.
        driver.send(.heard("Pasta", isFinal: false), after: 1)
        driver.send(.micTapped)
        #expect(driver.sent == ["Pasta"])
        // The mic while listening without words: voice mode ends.
        var idle = Driver()
        idle.send(.micTapped)
        idle.send(.micTapped, after: 1)
        #expect(idle.ending == .byPerson)
        // Typing stops everything.
        var typing = Driver()
        typing.send(.start(opening: opening, listens: true))
        #expect(typing.send(.typing) == [.stopSpeaking, .keepAwake(false), .end(.typing)])
        // A phone call (or the background, or Close).
        var call = Driver()
        call.send(.micTapped)
        #expect(call.send(.interrupted) == [.stopListening, .keepAwake(false), .end(.interrupted)])
        #expect(call.send(.interrupted).isEmpty)
        // Stop.
        var stop = Driver()
        stop.send(.micTapped)
        stop.say("Hi Nina")
        #expect(stop.send(.stopTapped).suffix(2) == [.keepAwake(false), .end(.byPerson)])
        // A late answer after Stop is ignored.
        #expect(stop.send(.answered(reply: "Hi!", proposal: nil)).isEmpty)
    }

    @Test func problemsAndAFailingVoice() {
        var driver = Driver()
        driver.send(.micTapped)
        driver.send(.listenFailed(.noMicrophone), after: 1)
        #expect(driver.speaking == CallScript.problem(.noMicrophone, language: .english))
        driver.spoken()
        #expect(driver.ending == .problem && driver.flow.problem == .noMicrophone)
        #expect(VoiceChatScript.status(driver.flow) == CallFlow.Problem.noMicrophone.title)
        // An answer that failed: one line, then voice mode ends; a stopped one ends quietly.
        var failed = Driver()
        failed.send(.micTapped)
        failed.say("Plan my week")
        failed.send(.answerFailed(quietly: false), after: 2)
        #expect(failed.speaking?.caption == "That didn't work – the details are on screen.")
        failed.spoken()
        #expect(failed.ending == .problem)
        var stopped = Driver()
        stopped.send(.micTapped)
        stopped.say("Plan my week")
        #expect(stopped.send(.answerFailed(quietly: true)).suffix(2) == [.keepAwake(false), .end(.byPerson)])
        // ElevenLabs fails: the same line again with the device's voice.
        var voice = Driver()
        voice.flow = VoiceChatFlow(language: .english, usesSystemVoice: false)
        voice.send(.start(opening: opening, listens: true))
        #expect(voice.send(.voiceFailed) == [.useSystemVoice, .speak(opening)])
        #expect(voice.send(.voiceFailed).isEmpty)
        // Only hesitation is no message: voice mode ends instead of sending "um".
        var um = Driver()
        um.send(.micTapped)
        um.say("Ähm")
        #expect(um.sent.isEmpty && um.ending == .silence)
        // "Yes" or "thanks" are messages (Nina may have asked something).
        #expect(VoiceChatScript.saysSomething("Yes") && VoiceChatScript.saysSomething("Thanks") && !VoiceChatScript.saysSomething("hm, äh"))
    }

    @Test func aRequestStartedElsewhere() {
        // A suggestion tapped while Nina listens: the microphone goes, the answer is read out.
        var driver = Driver()
        driver.send(.micTapped)
        driver.send(.requestStarted, after: 1)
        #expect(driver.flow.phase == .waiting && !driver.listening)
        driver.send(.answered(reply: "A steady week.", proposal: nil), after: 3)
        #expect(driver.speaking?.caption == "A steady week.")
        // Voice mode off: a request started elsewhere changes nothing.
        var off = Driver()
        #expect(off.send(.requestStarted).isEmpty && off.send(.answered(reply: "Hi", proposal: nil)).isEmpty)
    }

    @Test func talkToNinaStartsLikeTheCheckIn() {
        let allDone = CallScript.line(.allDone, language: .english)
        // Today's 🎙: Nina just listens.
        #expect(VoiceChatStart.event(origin: .button, reason: nil, stillNeeded: true, opening: opening)
            == .start(opening: nil, listens: true))
        #expect(VoiceChatStart.event(origin: .button, reason: nil, stillNeeded: false, opening: opening)
            == .start(opening: nil, listens: true))
        // The notification's Talk to Nina and the alarm: the opening, then the microphone.
        #expect(VoiceChatStart.event(origin: .notification, reason: "evening", stillNeeded: true, opening: opening)
            == .start(opening: opening, listens: true))
        // A link (or the notification's own tap) never opens the microphone by itself.
        #expect(VoiceChatStart.event(origin: .link, reason: nil, stillNeeded: true, opening: opening) == .prepare(opening: opening))
        #expect(VoiceChatStart.event(origin: .link, reason: "evening", stillNeeded: true, opening: opening) == .prepare(opening: opening))
        // A ring after everything was logged: "all done", no microphone.
        #expect(VoiceChatStart.event(origin: .notification, reason: nil, stillNeeded: false, opening: opening)
            == .start(opening: allDone, listens: false))
        #expect(VoiceChatStart.event(origin: .link, reason: "evening", stillNeeded: false, opening: opening)
            == .start(opening: allDone, listens: false))
    }

    @Test func askNinaHearsItIsSpoken() {
        let plain = VoiceChatStart.aiNote(opening: nil)
        #expect(plain.contains("by voice") && plain.contains("propose_changes") && !plain.contains("check-in"))
        let checkIn = VoiceChatStart.aiNote(opening: opening.caption)
        #expect(checkIn.contains("evening check-in") && checkIn.contains(opening.caption))
    }

    @Test func linesUseNinasVoice() {
        for language in CallLanguage.allCases {
            let lines = [VoiceChatScript.confirmAgain(language), VoiceChatScript.declined(language), VoiceChatScript.failed(language),
                         VoiceChatScript.saveFailed(language)]
            for line in lines {
                #expect(!VoiceLint.isLoaded(line.caption) && !VoiceLint.isLoaded(line.caption, patterns: VoiceLint.germanPatterns))
            }
            #expect(VoiceChatScript.confirmQuestion(language) != VoiceChatScript.confirmQuestion(language == .german ? .english : .german))
        }
    }
}

/// Build 85: Ask Nina's answer read out – without Markdown marks, tables or long pages.
@Suite("Spoken replies")
struct SpokenReplyTests {
    @Test func markdownBecomesSentences() {
        let answer = """
            A steady week. You logged **6 of 7 days** and averaged *2,280 kcal*.

            - **Protein:** 148 g a day
            - Fiber: 27 g

            See [your patterns](nina://patterns) for more.
            """
        #expect(SpokenReply.text(answer, language: .english)
            == "A steady week. You logged 6 of 7 days and averaged 2,280 kcal. Protein: 148 g a day. Fiber: 27 g. See your patterns for more.")
        // CallLine makes it speakable: "2280 calories", "148 grams".
        let line = CallLine(.reply, SpokenReply.text(answer, language: .english), language: .english)
        #expect(line.spoken.contains("averaged 2280 calories") && line.spoken.contains("148 grams a day"))
    }

    @Test func tablesAndCodeStayOnScreen() {
        let answer = "Here's your week:\n\n| Day | kcal |\n|---|---|\n| Mon | 2,100 |\n\nMostly on target."
        #expect(SpokenReply.text(answer, language: .english) == "Here's your week. Mostly on target. The details are on screen.")
        #expect(SpokenReply.text("| a |\n|---|\n| b |", language: .german) == "Die Details stehen am Bildschirm.")
        #expect(SpokenReply.text("", language: .english) == "")
        // snake_case and a lone star stay.
        #expect(SpokenReply.plain("use_case 2 * 3 _italic_") == "use_case 2 * 3 italic")
    }

    @Test func theLastTurnIsRead() {
        let lines = [
            AIChatLine(id: "q1", kind: .question, text: "Hi"),
            AIChatLine(id: "a1", kind: .answer, text: "Hi! How can I help?"),
            AIChatLine(id: "q2", kind: .question, text: "Two eggs for breakfast"),
            AIChatLine(id: "t", kind: .thinking, text: "Looking up eggs"),
            AIChatLine(id: "a2", kind: .answer, text: "Here's breakfast."),
            AIChatLine(id: "p", kind: .proposal, proposalID: "toolu_7"),
            AIChatLine(id: "a3", kind: .answer, text: "  It's 156 kcal.  "),
        ]
        let latest = SpokenReply.latest(lines)
        #expect(latest.answer == "Here's breakfast.\n\nIt's 156 kcal.")
        #expect(latest.proposals == ["toolu_7"])
        #expect(SpokenReply.latest([]).answer.isEmpty)
        #expect(SpokenReply.latest(Array(lines.prefix(3))).answer.isEmpty)
    }

    @Test func longAnswersStopAtASentence() {
        let sentence = "This is a sentence about your meals and how they went today. "
        let long = String(repeating: sentence, count: 20)
        let text = SpokenReply.text(long, language: .english)
        #expect(text.count <= SpokenReply.limit + 30)
        #expect(text.hasSuffix("today. The rest is on screen."))
        #expect(SpokenReply.text(long, language: .german).hasSuffix("Den Rest siehst du am Bildschirm."))
    }
}
