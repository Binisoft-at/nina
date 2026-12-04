import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

/// The tour in chapters (round 6): Basics first (nine steps), then the coach and Everywhere when
/// wanted; "What's new" stays by `since:`; every iPhone text has at most two sentences.
@Suite("Tour chapters")
struct NinaTourChapterTests {
    static let basicsRun = ["welcome", "log", "quick", "undo", "move", "plan", "water", "daytype", "basicsDone"]

    /// Sentences in a text: a stop, question or exclamation mark (maybe before a closing quote)
    /// followed by a space and anything but a lower-case letter, a dash or a bracket.
    static func sentences(_ text: String) -> Int {
        let pattern = "[.?!][\u{201D}\"]?\\s+(?=[^a-z\u{2013}(])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        let range = NSRange(text.startIndex..., in: text)
        return regex.numberOfMatches(in: text, range: range) + 1
    }

    /// The intro and end steps a chapter run adds around its catalog steps.
    static var frameSteps: [TourStep<NinaTourSnapshot>] {
        [NinaTour.coachIntro, NinaTour.everywhereIntro, NinaTour.basicsDone, NinaTour.coachDone]
    }

    @Test func sentenceCounting() {
        #expect(Self.sentences("Tap it. Then this.") == 2)
        #expect(Self.sentences("Tennis on Thursday? Touch and hold it.") == 2)
        #expect(Self.sentences("Type \u{201C}2 eggs\u{201D}. Return logs it.") == 2)
        #expect(Self.sentences("Old logs? ⋯ → Create… → Import My Data.") == 2)
        #expect(Self.sentences("About 1,000 foods – 0.1 cm at a time.") == 1)
        #expect(Self.sentences("Asks \u{201C}Make it a tennis day?\u{201D} – only your tap.") == 1)
    }

    @Test func everyStepIsInExactlyOneChapter() {
        let inChapters = NinaTour.chapters.flatMap(\.stepIDs)
        #expect(inChapters.count == Set(inChapters).count, "a step is in two chapters")
        #expect(Set(inChapters) == Set(NinaTour.catalog.steps.map(\.id)), "a step is in no chapter, or a chapter names an unknown step")
        let catalogIDs = Set(NinaTour.catalog.allSteps.map(\.id))
        for step in Self.frameSteps {
            #expect(!catalogIDs.contains(step.id), "\(step.id) collides with a catalog step")
        }
    }

    /// The first run (and a replay without a chapter picked) is Basics: "Step 1 of 9", every step
    /// hands-on, and the welcome step offers the other chapters.
    @Test func firstRunIsBasicsInNineSteps() {
        let run = NinaTour.run(requested: NinaTour.catalog.steps(newerThan: 0), chapter: nil, startAt: nil)
        #expect(run.chapterID == "basics")
        #expect(run.stepIDs == Self.basicsRun)
        #expect(run.steps.count == 9)
        #expect(run.offersChapters)
        #expect(run.startAt == nil)
        for step in run.steps.dropFirst().dropLast() {
            #expect(!step.goal.isManual, "\(step.id): Basics is hands-on, every step ticks itself off")
        }
        let progress = TourProgress(steps: run.steps, start: NinaTourSnapshot())
        #expect(progress.primaryTitle == "Let's Go")
    }

    @Test func eachChapterEndOffersTheNext() {
        #expect(NinaTour.chapter(after: "basics")?.id == "coach")
        #expect(NinaTour.chapter(after: "coach")?.id == "everywhere")
        #expect(NinaTour.chapter(after: "everywhere") == nil)
        #expect(NinaTour.steps(chapter: "basics").last?.id == "basicsDone")
        let coach = NinaTour.steps(chapter: "coach").map(\.id)
        #expect(coach.first == "coachIntro")
        #expect(coach.last == "coachDone")
        #expect(Array(coach.dropFirst().dropLast()) == NinaTour.coach.stepIDs)
        let everywhere = NinaTour.steps(chapter: "everywhere").map(\.id)
        #expect(everywhere.first == "everywhereIntro")
        #expect(everywhere.last == "finish")
        #expect(everywhere.dropLast().last == "everywhere")
        // The coach chapter starts hands-on right after its intro.
        #expect(coach.dropFirst().first == "checks")
    }

    /// Settings → Replay the Tour → a chapter opens that chapter; Everything is every step once,
    /// one welcome and one finish; an id Nina doesn't know falls back to Basics.
    @Test func aPickedChapterOpensIt() {
        let all = NinaTour.catalog.allSteps
        #expect(NinaTour.run(requested: all, chapter: "coach", startAt: nil).stepIDs == NinaTour.steps(chapter: "coach").map(\.id))
        #expect(!NinaTour.run(requested: all, chapter: "coach", startAt: nil).offersChapters)
        let everything = NinaTour.run(requested: all, chapter: NinaTour.everything, startAt: nil)
        #expect(everything.chapterID == "everything")
        #expect(everything.stepIDs.first == "welcome")
        #expect(everything.stepIDs.last == "finish")
        #expect(everything.steps.count == all.count)
        #expect(Set(everything.stepIDs) == Set(all.map(\.id)))
        #expect(!everything.offersChapters)
        #expect(NinaTour.run(requested: all, chapter: "nonsense", startAt: nil).stepIDs == Self.basicsRun)
    }

    /// `-TourStep <id>` (screenshots) opens the chapter the step is in, at that step: "quick" is
    /// step 3 of 9; finish is the last chapter's end; a step in no chapter opens everything.
    @Test func aStartingStepOpensItsChapter() {
        let all = NinaTour.catalog.allSteps
        let quick = NinaTour.run(requested: all, chapter: nil, startAt: "quick")
        #expect(quick.chapterID == "basics")
        #expect(quick.startAt == "quick")
        let progress = TourProgress(steps: quick.steps, start: NinaTourSnapshot(), startAt: quick.startAt)
        #expect(progress.step?.id == "quick")
        #expect(progress.index == 2)
        #expect(progress.steps.count == 9)
        #expect(NinaTour.run(requested: all, chapter: nil, startAt: "photos").chapterID == "coach")
        #expect(NinaTour.run(requested: all, chapter: nil, startAt: "coachDone").chapterID == "coach")
        #expect(NinaTour.run(requested: all, chapter: nil, startAt: "thalia").chapterID == "everywhere")
        #expect(NinaTour.run(requested: all, chapter: nil, startAt: "welcome").chapterID == "basics")
        #expect(NinaTour.run(requested: all, chapter: nil, startAt: "finish").chapterID == "everywhere")
        #expect(NinaTour.run(requested: all, chapter: nil, startAt: "whats-new").chapterID == "everything")
    }

    /// "What's new" ignores the chapters: the new steps in catalog order, framed as before.
    @Test func whatsNewStaysAsItWas() {
        for seen in 1..<NinaTour.version {
            let requested = NinaTour.catalog.steps(newerThan: seen)
            let run = NinaTour.run(requested: requested, chapter: nil, startAt: nil)
            #expect(run.chapterID == nil)
            #expect(run.stepIDs == requested.map(\.id))
            #expect(run.stepIDs.first == "whats-new")
            #expect(!run.offersChapters)
            // A chapter picked before doesn't take over What's new either.
            #expect(NinaTour.run(requested: requested, chapter: "coach", startAt: nil).stepIDs == requested.map(\.id))
        }
    }

    @Test func chaptersHaveWordsForTheChooser() {
        #expect(NinaTour.chapters.map(\.id) == ["basics", "coach", "everywhere"])
        for chapter in NinaTour.chapters {
            #expect(!chapter.title.isEmpty)
            #expect(!chapter.summary.isEmpty)
            #expect(!chapter.symbol.isEmpty)
            #expect(NinaTour.chapter(chapter.id) == chapter)
            #expect(NinaTour.stepCount(chapter: chapter.id) == chapter.stepIDs.count + 2)
        }
        #expect(NinaTour.stepCount(chapter: "basics") == 9)
        #expect(NinaTour.chapter(containing: "daytype")?.id == "basics")
        #expect(NinaTour.chapter(containing: "plan-ahead")?.id == "coach")
        #expect(NinaTour.chapter(containing: "aiPackage")?.id == "everywhere")
    }

    /// At most two sentences on iPhone and iPad (the Mac texts may name menus and shortcuts too);
    /// the kit's welcome, What's new and finish texts are its own.
    @Test func iPhoneTextsHaveAtMostTwoSentences() {
        for step in NinaTour.catalog.steps + Self.frameSteps {
            #expect(Self.sentences(step.body) <= 2, "\(step.id) has \(Self.sentences(step.body)) sentences")
            #expect(!step.macBody.isEmpty)
        }
    }

    @Test func introAndEndStepsAreReadOnlyWithMacTexts() {
        for step in Self.frameSteps {
            #expect(step.goal.isManual, "\(step.id) is read-only")
            #expect(step.macBody != step.body, "\(step.id) needs its own Mac text")
            #expect(!step.title.isEmpty)
        }
        // An intro opens its chapter (Let's Go); an end closes it (Done – the app offers the next
        // chapter there).
        let coach = NinaTour.steps(chapter: "coach")
        #expect(TourProgress(steps: coach, start: NinaTourSnapshot()).primaryTitle == "Let's Go")
        for id in ["basics", "coach"] {
            let steps = NinaTour.steps(chapter: id)
            let end = TourProgress(steps: steps, start: NinaTourSnapshot(), startAt: steps.last?.id)
            #expect(end.isLast)
            #expect(end.primaryTitle == "Done")
        }
        // The ends point to where the tour can be replayed.
        #expect(NinaTour.basicsDone.body.contains("Settings"))
        #expect(NinaTour.basicsDone.macBody.contains("Help → Nina Tour"))
    }
}
