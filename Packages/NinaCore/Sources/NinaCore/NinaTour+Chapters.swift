import Foundation
import BinisoftKitCore

// The tour in chapters (round 6): the first run is Basics – nine steps, about two minutes – and
// its last step offers the coach next; the coach's last step offers Everywhere. Settings → Replay
// the Tour opens any chapter, and the welcome step lets you pick one. "What's new" ignores the
// chapters: after an update it shows the steps added since the version someone took (`since:`),
// in catalog order, as before.

/// A part of the tour that runs on its own.
public struct NinaTourChapter: Identifiable, Equatable, Sendable {
    /// "basics", "coach", "everywhere".
    public let id: String
    /// "Basics", "The Coach", "Everywhere".
    public let title: String
    /// One line for the chooser.
    public let summary: String
    public let symbol: String
    /// The catalog steps of the chapter, in the chapter's order (without its intro and end).
    public let stepIDs: [String]

    public init(id: String, title: String, summary: String, symbol: String, stepIDs: [String]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.symbol = symbol
        self.stepIDs = stepIDs
    }
}

/// What a tour request opens: the steps in order, which chapter they are (nil for What's new or a
/// list of its own), where to start, and whether the welcome step offers the other chapters.
public struct NinaTourRun {
    /// A chapter's id, `NinaTour.everything`, or nil.
    public let chapterID: String?
    public let steps: [TourStep<NinaTourSnapshot>]
    /// The step to open first (`-TourStep <id>` for screenshots); nil = the first one.
    public let startAt: String?

    public init(chapterID: String?, steps: [TourStep<NinaTourSnapshot>], startAt: String?) {
        self.chapterID = chapterID
        self.steps = steps
        self.startAt = startAt
    }

    /// The welcome step offers the chapters (Basics, the Coach, Everything) – a Basics run only.
    public var offersChapters: Bool { chapterID == NinaTour.basics.id }

    public var stepIDs: [String] { steps.map(\.id) }
}

extension NinaTour {
    /// The chooser's "all chapters in a row".
    public static let everything = "everything"

    /// Diary basics: log, type a meal, undo, move, confirm a planned meal, water, the day type.
    public static let basics = NinaTourChapter(
        id: "basics", title: "Basics", summary: "Log, fix, plan and drink – about 2 minutes", symbol: "fork.knife",
        stepIDs: ["log", "quick", "undo", "move", "plan", "water", "daytype"]
    )

    /// The coach: checks, weigh-in, tape, protein, Progress and Nutrition (the average, markers,
    /// patterns), the check-in and the evening's Your day, photos, the guided goal, planning ahead
    /// (day types, tomorrow's food, the week in Plan).
    public static let coach = NinaTourChapter(
        id: "coach", title: "The Coach", summary: "Checks, weigh-ins, your nutrition, the check-in and planning ahead",
        symbol: "figure",
        stepIDs: ["checks", "leanCoach", "allChecked", "weigh-in", "measure", "protein", "progress", "chartScrub", "nutritionFocus",
                  "nutrientMarkers", "nutritionPatterns", "checkin", "checkinFast", "yourDay", "nutritionScore", "scoreVariety", "photos", "goalSetup",
                  "plan-ahead", "planFood", "planDayTypes", "planWeek"]
    )

    /// Everything around the diary: creating and importing, Today's band and meal cards, faster
    /// logging, the watch, widgets, Siri and reminders, the Mac, Apple Health, backups and Thalia.
    public static let everywhere = NinaTourChapter(
        id: "everywhere", title: "Everywhere", summary: "Import, the AI Package, watch, widgets, Siri and backups",
        symbol: "sparkles",
        stepIDs: ["create", "setup-ai", "aiPackage", "aiPackageFillDays", "meetNina", "askNina", "omniLog", "logField", "startInField", "reviewBeforeAdding", "photoLog", "talkToNina", "talkInAskNina",
                  "eveningCheckIn", "checkInAlarm", "aiSummaries", "ninaRemembers", "clipboardImport", "heroBand", "usualMeal", "foldMeals", "logTools",
                  "adjustMeal", "quickAddSmarter", "recentsPerMeal", "searchLog", "undoBar", "undoLater", "dragdrop", "watchCoach",
                  "watchPages", "watchLog", "watchHealth", "coachWidget", "widgetButtons", "moreWidgets", "siri", "reminderAnswers", "menubar",
                  "menubarChecks", "healthBody", "history", "backup", "autobackup", "backupList", "thalia", "thaliaChecks", "heraScore",
                  "backgroundWeighIns", "everywhere"]
    )

    /// In order: each one's end offers the next.
    public static let chapters: [NinaTourChapter] = [basics, coach, everywhere]

    public static func chapter(_ id: String) -> NinaTourChapter? {
        chapters.first { $0.id == id }
    }

    /// The chapter a catalog step is in (the welcome step: Basics).
    public static func chapter(containing stepID: String) -> NinaTourChapter? {
        if stepID == catalog.welcome.id { return basics }
        if let chapter = chapters.first(where: { $0.stepIDs.contains(stepID) }) { return chapter }
        return chapters.first { chapter in steps(chapter: chapter.id).contains { $0.id == stepID } }
    }

    /// The chapter the end of `id` offers next; nil after the last.
    public static func chapter(after id: String) -> NinaTourChapter? {
        guard let index = chapters.firstIndex(where: { $0.id == id }), index + 1 < chapters.count else { return nil }
        return chapters[index + 1]
    }

    // MARK: Intro and end steps

    /// The coach chapter's first step when it runs on its own.
    public static let coachIntro = TourStep<NinaTourSnapshot>(
        id: "coachIntro", symbol: "figure", title: "The coach",
        body: "Your plan on the practice day: day types, daily checks, weigh-ins, measuring and the weekly check-in. Nothing here touches your real plan.",
        macBody: "Your plan on the practice day: day types, daily checks, weigh-ins, measuring and the weekly check-in – with the File and Day menus too. Nothing here touches your real plan.",
        goal: .none
    )

    /// Everywhere's first step.
    public static let everywhereIntro = TourStep<NinaTourSnapshot>(
        id: "everywhereIntro", symbol: "sparkles", title: "Everywhere",
        body: "Creating and importing, the AI Package, your Apple Watch, widgets, Siri and your backups. Most steps are to read – Continue moves on.",
        macBody: "Creating and importing, the AI Package, the menu bar, your iPhone's widgets and Apple Watch, Siri and your backups. Most steps are to read – Continue moves on.",
        goal: .none
    )

    /// The end of Basics: it offers the coach.
    public static let basicsDone = TourStep<NinaTourSnapshot>(
        id: "basicsDone", symbol: "checkmark.seal", title: "Basics done",
        body: "That's your diary: log, fix, plan and drink. Next, the coach shows day types, checks, weigh-ins and the weekly check-in – or come back any time from Settings.",
        macBody: "That's your diary: log, fix, plan and drink. Next, the coach shows day types, checks, weigh-ins and the weekly check-in – or come back any time from Help → Nina Tour.",
        goal: .none
    )

    /// The end of the coach: it offers Everywhere.
    public static let coachDone = TourStep<NinaTourSnapshot>(
        id: "coachDone", symbol: "checkmark.seal", title: "Coach done",
        body: "That's the coach. The last chapter shows what's around it: importing with your AI, your watch, widgets, Siri and your backups.",
        macBody: "That's the coach. The last chapter shows what's around it: importing with your AI, the menu bar, your iPhone and Apple Watch, Siri and your backups.",
        goal: .none
    )

    /// The steps a chapter shows, intro and end included: Basics opens with the welcome step; the
    /// last chapter ends with the catalog's finish. `everything`: all chapters in a row between
    /// welcome and finish. Unknown ids: Basics.
    public static func steps(chapter id: String) -> [TourStep<NinaTourSnapshot>] {
        let byID = Dictionary(uniqueKeysWithValues: catalog.steps.map { ($0.id, $0) })
        func own(_ chapter: NinaTourChapter) -> [TourStep<NinaTourSnapshot>] {
            chapter.stepIDs.compactMap { byID[$0] }
        }
        switch id {
        case everything:
            return [catalog.welcome] + chapters.flatMap(own) + [catalog.finish]
        case coach.id:
            return [coachIntro] + own(coach) + [coachDone]
        case everywhere.id:
            return [everywhereIntro] + own(everywhere) + [catalog.finish]
        default:
            return [catalog.welcome] + own(basics) + [basicsDone]
        }
    }

    /// What a tour request opens. `requested`: what the app asked for – the whole catalog on the
    /// first run and on a replay, "What's new" after an update. `chapter`: one picked in Settings
    /// (a chapter id or `everything`). `startAt`: a step to open first (screenshots).
    /// - The whole catalog runs as a chapter: the one picked, else the one `startAt` is in (all
    ///   chapters when it is in none, like finish), else Basics with the chooser on its welcome step.
    /// - Anything else ("What's new") runs as it is.
    public static func run(requested: [TourStep<NinaTourSnapshot>], chapter: String?, startAt: String?) -> NinaTourRun {
        guard requested.first?.id == catalog.welcome.id else {
            return NinaTourRun(chapterID: nil, steps: requested, startAt: startAt)
        }
        if let chapter, chapter == everything || self.chapter(chapter) != nil {
            return NinaTourRun(chapterID: chapter, steps: steps(chapter: chapter), startAt: startAt)
        }
        if let startAt {
            let found = self.chapter(containing: startAt)?.id ?? everything
            return NinaTourRun(chapterID: found, steps: steps(chapter: found), startAt: startAt)
        }
        return NinaTourRun(chapterID: basics.id, steps: steps(chapter: basics.id), startAt: nil)
    }

    /// The step count of a chapter run, for the chooser ("9 steps").
    public static func stepCount(chapter id: String) -> Int {
        steps(chapter: id).count
    }
}
