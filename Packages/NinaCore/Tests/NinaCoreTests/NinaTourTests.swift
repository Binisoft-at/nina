import Testing
import BinisoftKitCore
@testable import NinaCore

/// The coach steps of tour version 3 (day types, daily checks, protein per meal, weigh-in,
/// measurements, Progress, check-in), the steps of version 4 (progress photos, the coach on the
/// watch, body data from Apple Health, importing the weight & body history) and version 6: recents
/// per meal, day types in the Plan tab, the iPhone's Health numbers on the watch, Thalia (one switch
/// for all devices, now with the morning weight – version 5's step, shown again), backing up
/// everything and moving entries to another day, the weekly backup, Siri and controls, the Coach
/// widget, and the Mac's names and menu bar. Version 5 (Thalia alone) is on TestFlight. Version 9
/// (round 6): the suggested usual meal, Undo in the bar, the checks in the summary card and the
/// menu bar's ring; the chapters are in NinaTourChapterTests.swift. Version 11 (rounds 7 and 8):
/// Today's band and meal cards, planning tomorrow's food, Search, Plan's week, Nutrition, the
/// watch, widgets, Siri and the AI Package filling days – with the usual-meal, watch and Siri
/// steps shown again with new texts.
@Suite("Coach tour")
struct CoachTourTests {
    static let coachSteps = ["daytype", "plan-ahead", "checks", "protein", "weigh-in", "measure", "progress", "checkin"]
    static let versionFourSteps = ["photos", "watchCoach", "healthBody", "history"]
    /// Version 5's only step (Thalia) moved to version 6 with its new texts.
    static let versionFiveSteps: [String] = []
    static let versionSevenSteps = ["dragdrop", "backgroundWeighIns", "backupList"]
    static let versionEightSteps = ["aiPackage", "quickAddSmarter", "adjustMeal"]
    /// Its usual meal and watch pages came back in version 11 with new texts.
    static let versionNineSteps = ["undoBar", "allChecked", "menubarChecks", "checkinFast", "chartScrub"]
    static let versionTenSteps = ["clipboardImport", "thaliaChecks"]
    /// Rounds 7 and 8, in tour order ("What's new" for 1.7.0).
    static let versionElevenSteps = ["heroBand", "usualMeal", "planFood", "logTools", "searchLog", "undoLater", "goalSetup",
                                     "planWeek", "nutritionFocus", "nutrientMarkers", "nutritionPatterns", "yourDay",
                                     "watchPages", "watchLog", "widgetButtons", "moreWidgets", "siri", "reminderAnswers",
                                     "aiPackageFillDays", "meetNina", "askNina", "aiSummaries"]
    /// Round 9 (1.8.0): Log Food's field names the day and Nina adds what the library doesn't know.
    static let versionTwelveSteps = ["omniLog"]
    /// Round 10 (1.9.0): the field on Today, Nina's review, meal photos, talking to Nina and the
    /// evening check-in, the coach card, the nutrition score and Hera.
    static let versionThirteenSteps = ["logField", "reviewBeforeAdding", "photoLog", "talkToNina", "eveningCheckIn",
                                       "startInField", "leanCoach", "nutritionScore", "heraScore"]
    /// The evening check-in that rings like an alarm (AlarmKit, iPhone and iPad).
    static let versionFourteenSteps = ["checkInAlarm"]
    /// Round 11: folding meals, talking in Ask Nina, Nina's notes and fills, the score's new parts.
    static let versionFifteenSteps = ["foldMeals", "talkInAskNina", "ninaRemembers", "scoreVariety"]
    /// The steps from version 14 on, then the end (kept apart so the long lists type-check quickly).
    static let fromFourteen: [String] = versionFourteenSteps + versionFifteenSteps + ["finish"]
    /// The steps after version 6, in tour order.
    static var laterSteps: [String] {
        versionSevenSteps + versionEightSteps + versionNineSteps + versionTenSteps + versionElevenSteps + versionTwelveSteps
            + versionThirteenSteps + versionFourteenSteps + versionFifteenSteps
    }
    /// Siri came back in version 11 with its new phrases and controls.
    static let versionSixSteps = ["recentsPerMeal", "planDayTypes", "watchHealth", "thalia", "backup", "autobackup",
                                  "coachWidget", "menubar"]

    @Test func versionThreeAddsTheCoachSteps() {
        let ids = NinaTour.catalog.steps.filter { $0.since == 3 }.map(\.id)
        #expect(ids == Self.coachSteps)
        for step in NinaTour.catalog.steps where step.since == 3 {
            #expect(step.macBody != step.body, "\(step.id) needs its own Mac text")
            #expect(!step.macBody.isEmpty)
        }
    }

    @Test func versionFourAddsPhotosWatchHealthAndHistory() {
        let ids = NinaTour.catalog.steps.filter { $0.since == 4 }.map(\.id)
        #expect(ids == Self.versionFourSteps)
        for step in NinaTour.catalog.steps where step.since == 4 {
            #expect(step.macBody != step.body, "\(step.id) needs its own Mac text")
            #expect(!step.macBody.isEmpty)
            #expect(step.goal.isManual, "\(step.id) is read-only: nothing on the practice page to tick it off")
        }
    }

    /// Thalia (version 5) comes back in version 6: the morning weight too, and one switch for all
    /// devices (Settings → Thalia → An Thalia liefern).
    @Test func thaliaComesBackWithTheWeightAndOneSwitch() throws {
        #expect(NinaTour.catalog.steps.filter { $0.since == 5 }.isEmpty)
        let step = try #require(NinaTour.catalog.steps.first { $0.id == "thalia" })
        #expect(step.since == 6)
        #expect(step.goal.isManual, "read-only: the practice page has no Thalia")
        #expect(step.macBody != step.body)
        #expect(step.body.contains("morning weight"))
        #expect(step.body.contains("One switch for all your devices: Settings → Thalia → An Thalia liefern"))
        #expect(step.macBody.contains("Settings (⌘,) → Data → Thalia → An Thalia liefern"))
    }

    /// Version 6: Back Up Everything and Move to Day…; on the Mac also Search in the sidebar,
    /// ⌫ for the selected entries and ⌘C / ⌘V. Every version 6 step is read-only with its own
    /// Mac text.
    @Test func versionSixAddsBackupMoveAndFind() throws {
        #expect(NinaTour.version >= 6)
        let ids = NinaTour.catalog.steps.filter { $0.since == 6 }.map(\.id)
        #expect(ids == Self.versionSixSteps)
        for step in NinaTour.catalog.steps where step.since == 6 {
            #expect(step.goal.isManual, "\(step.id) is read-only: nothing on the practice page to tick it off")
            #expect(step.macBody != step.body, "\(step.id) needs its own Mac text")
            #expect(!step.macBody.isEmpty)
        }
        let step = try #require(NinaTour.catalog.steps.first { $0.id == "backup" })
        #expect(step.body.contains("Settings → Import & Export → Back Up Everything"))
        #expect(step.body.contains("in one folder"))
        #expect(step.body.contains("Move to Day…"))
        #expect(step.macBody.contains("File → Back Up Nina… (⇧⌘B)"))
        #expect(step.macBody.contains("in one folder"))
        #expect(step.macBody.contains("Search in the sidebar (⇧⌘F)"))
        #expect(step.macBody.contains("On Today, ⌫"))
        #expect(step.macBody.contains("⌘C"))
        #expect(step.macBody.contains("Move to Day…"))
    }

    /// Version 7: dragging entries to another day (and the Mac's Settings tabs), scale weigh-ins
    /// reaching the widget and the watch in the background, and the list of automatic backups.
    @Test func versionSevenAddsDragBackgroundWeighInsAndTheBackupList() throws {
        #expect(NinaTour.version >= 7)
        let ids = NinaTour.catalog.steps.filter { $0.since == 7 }.map(\.id)
        #expect(ids == Self.versionSevenSteps)
        for step in NinaTour.catalog.steps where step.since == 7 {
            #expect(step.goal.isManual, "\(step.id) is read-only: nothing on the practice page to tick it off")
            #expect(step.macBody != step.body, "\(step.id) needs its own Mac text")
            #expect(!step.macBody.isEmpty)
        }
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        #expect(byID["dragdrop"]?.body.contains("week strip") == true)
        #expect(byID["dragdrop"]?.macBody.contains("hold ⌥ to copy") == true)
        #expect(byID["dragdrop"]?.macBody.contains("Settings (⌘,) now has a tab for each topic") == true)
        #expect(byID["backgroundWeighIns"]?.body.contains("Settings → Apple Health → Weight") == true)
        #expect(byID["backupList"]?.body.contains("Settings → Import & Export → Backups on This iPhone") == true)
        #expect(byID["backupList"]?.macBody.contains("Settings (⌘,) → Data → Import & Export… → Backups on This Mac") == true)
        #expect(byID["watchHealth"]?.body.contains("in the background") == true)
        #expect(byID["autobackup"]?.macBody.contains("Settings (⌘,) → Data → Import & Export…") == true)
    }

    /// The round's new things, each where it really is.
    @Test func versionSixTextsNameThePathsThatExist() throws {
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        let backup = try #require(byID["autobackup"])
        #expect(backup.body.contains("keeps the last 4"))
        #expect(backup.body.contains("On My iPhone → Nina"))
        #expect(backup.body.contains("Choose Folder…"))
        #expect(backup.macBody.contains("Back Up Automatically Every Week"))
        #expect(backup.macBody.contains("off on the Mac"))
        #expect(byID["recentsPerMeal"]?.body.contains("\u{201C}Mostly at breakfast\u{201D}") == true)
        #expect(byID["planDayTypes"]?.body.contains("Back to Schedule") == true)
        #expect(byID["planDayTypes"]?.macBody.contains("Plan (⌘4)") == true)
        #expect(byID["siri"]?.body.contains("Log weight in Nina") == true)
        #expect(byID["siri"]?.body.contains("Heute ist ein Tennistag in Nina") == true)
        #expect(byID["siri"]?.body.contains("Add a Control → Nina") == true)
        #expect(byID["coachWidget"]?.body.contains("Coach widget") == true)
        #expect(byID["coachWidget"]?.macBody.contains("On your iPhone") == true)
        #expect(byID["watchHealth"]?.macBody.contains("can't read Apple Health") == true)
        let menuBar = try #require(byID["menubar"])
        #expect(menuBar.macBody.contains("Today (⌘1)"))
        #expect(menuBar.macBody.contains("Nutrition (⌘5)"))
        #expect(menuBar.macBody.contains("Settings (⌘,) → General → Menu Bar"))
        #expect(menuBar.body.contains("Progress → Nutrition"))
        // Nina is kcal only, its Mac pages are Today and Nutrition, and Back Up Everything is a folder.
        for step in NinaTour.catalog.allSteps {
            for text in [step.body, step.macBody] {
                #expect(!text.contains("kJ"), "\(step.id) names kJ")
                #expect(!text.contains("Insights"), "\(step.id) names Insights")
                #expect(!text.contains("In the diary"), "\(step.id) names the old Mac page")
                #expect(!text.contains("one file"), "\(step.id): a backup is a folder")
            }
        }
    }

    /// What's new keeps the tour's order, so the version 6 steps sit next to their topics
    /// (recents after logging, day types in Plan after planning ahead, the watch's Health numbers
    /// after the watch coach).
    @Test func peopleWhoTookVersionTwoSeeTheCoachAndTheNewerSteps() {
        let ids = NinaTour.catalog.steps(newerThan: 2).map(\.id)
        let newer: [String] = ["recentsPerMeal", "daytype", "plan-ahead", "planDayTypes", "checks", "protein", "weigh-in",
                               "measure", "progress", "checkin", "photos", "watchCoach", "watchHealth", "healthBody", "history",
                               "thalia", "backup", "autobackup", "coachWidget", "menubar"] + Self.laterSteps
        #expect(ids == ["whats-new"] + newer + ["finish"])
        let all: [String] = Self.coachSteps + Self.versionFourSteps + Self.versionFiveSteps + Self.versionSixSteps
            + Self.laterSteps
        #expect(Set(newer) == Set(all))
    }

    @Test func peopleWhoTookVersionThreeSeeTheVersionFourFiveAndSixSteps() {
        let ids = NinaTour.catalog.steps(newerThan: 3).map(\.id)
        let newer: [String] = ["recentsPerMeal", "planDayTypes", "photos", "watchCoach", "watchHealth", "healthBody", "history",
                               "thalia", "backup", "autobackup", "coachWidget", "menubar"] + Self.laterSteps
        #expect(ids == ["whats-new"] + newer + ["finish"])
        let all: [String] = Self.versionFourSteps + Self.versionFiveSteps + Self.versionSixSteps + Self.laterSteps
        #expect(Set(newer) == Set(all))
    }

    @Test func peopleWhoTookVersionFourSeeTheVersionSixSteps() {
        let ids = NinaTour.catalog.steps(newerThan: 4).map(\.id)
        let newer: [String] = Self.versionFiveSteps + Self.versionSixSteps + Self.laterSteps
        #expect(ids == ["whats-new"] + newer + ["finish"])
    }

    /// Version 5 is on TestFlight: those testers get the version 6 steps as "What's new" – Thalia
    /// again, with its new texts.
    @Test func peopleWhoTookVersionFiveSeeTheVersionSixSteps() {
        let ids = NinaTour.catalog.steps(newerThan: 5).map(\.id)
        let newer: [String] = Self.versionSixSteps + Self.laterSteps
        #expect(ids == ["whats-new"] + newer + ["finish"])
    }

    /// Build 22 (version 6) is on TestFlight: those testers get just the version 7 steps.
    @Test func peopleWhoTookVersionSixSeeTheVersionSevenSteps() {
        let ids = NinaTour.catalog.steps(newerThan: 6).map(\.id)
        #expect(ids == ["whats-new"] + Self.laterSteps + ["finish"])
    }

    /// Build 28 (version 7) is on TestFlight: those testers get the AI Package and Adjust & Log, and
    /// the version 9 steps after them.
    @Test func peopleWhoTookVersionSevenSeeTheVersionEightSteps() throws {
        #expect(NinaTour.version >= 8)
        let ids = NinaTour.catalog.steps(newerThan: 7).map(\.id)
        var expected: [String] = ["whats-new"] + Self.versionEightSteps + Self.versionNineSteps
        expected += Self.versionTenSteps + Self.versionElevenSteps
        expected += Self.versionTwelveSteps + Self.versionThirteenSteps + Self.fromFourteen
        #expect(ids == expected)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        for id in Self.versionEightSteps {
            let step = try #require(byID[id])
            #expect(step.goal.isManual, "\(id) is read-only: nothing on the practice page to tick it off")
            #expect(step.macBody != step.body, "\(id) needs its own Mac text")
        }
        #expect(byID["aiPackage"]?.body.contains("Create → AI Package") == true)
        #expect(byID["aiPackage"]?.macBody.contains("File → AI Package…") == true)
        #expect(byID["adjustMeal"]?.body.contains("Adjust & Log") == true)
        #expect(byID["adjustMeal"]?.body.contains("Remember these amounts") == true)
    }

    /// Version 10 (1.6.0): people who finished version 9 (1.5.0) see the clipboard import and the
    /// daily checks for Thalia – read-only, with their own Mac texts.
    @Test func peopleWhoTookVersionNineSeeTheClipboardAndThalia() throws {
        #expect(NinaTour.version >= 10)
        var expected: [String] = ["whats-new"] + Self.versionTenSteps + Self.versionElevenSteps
        expected += Self.versionTwelveSteps + Self.versionThirteenSteps + Self.fromFourteen
        #expect(NinaTour.catalog.steps(newerThan: 9).map(\.id) == expected)
        #expect(NinaTour.catalog.steps.filter { $0.since == 10 }.map(\.id) == Self.versionTenSteps)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        for id in Self.versionTenSteps {
            let step = try #require(byID[id])
            #expect(step.goal.isManual, "\(id) is read-only")
            #expect(step.macBody != step.body, "\(id) needs its own Mac text")
        }
        #expect(byID["clipboardImport"]?.body.contains("Import CSV") == true)
        #expect(byID["clipboardImport"]?.macBody.contains("File → Import CSV…") == true)
        #expect(byID["thaliaChecks"]?.body.contains("protein target") == true)
        #expect(NinaTour.everywhere.stepIDs.contains("clipboardImport"))
        #expect(NinaTour.everywhere.stepIDs.contains("thaliaChecks"))
    }

    /// Version 11 (rounds 7 and 8): people who finished version 10 see its steps, in tour order.
    /// Planning tomorrow's food ticks itself off on the practice page; the rest are read-only. Every
    /// step has its own Mac text and names the place that exists now.
    @Test func peopleWhoTookVersionTenSeeRoundsSevenAndEight() throws {
        #expect(NinaTour.version >= 11)
        let expected: [String] = ["whats-new"] + Self.versionElevenSteps + Self.versionTwelveSteps + Self.versionThirteenSteps
            + Self.fromFourteen
        #expect(NinaTour.catalog.steps(newerThan: 10).map(\.id) == expected)
        #expect(NinaTour.catalog.steps.filter { $0.since == 11 }.map(\.id) == Self.versionElevenSteps)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        for id in Self.versionElevenSteps {
            let step = try #require(byID[id])
            #expect(step.macBody != step.body, "\(id) needs its own Mac text")
            #expect(step.goal.isManual == (id != "planFood"), "\(id): only planning tomorrow's food is hands-on")
        }
        // Planning ahead is logging on a day ahead: Log Food's meal menu picks the day.
        var page = NinaTourSnapshot()
        page.plannedCount = 1
        var plan = TourProgress(steps: NinaTour.catalog.allSteps, start: page, startAt: "planFood")
        page.plannedCount = 2
        let planned = plan.observe(page)
        #expect(planned)
        #expect(byID["planFood"]?.body.contains("pick Tomorrow") == true)
        #expect(byID["usualMeal"]?.body.contains("Eaten") == true)
        #expect(byID["usualMeal"]?.macBody.contains("right-click") == true)
        #expect(byID["water"]?.body.contains("water line") == true)
        // The watch's pages are Today, Log and Coach now; the day type sits in the rings.
        #expect(byID["watchPages"]?.body.contains("Log and Coach") == true)
        #expect(byID["watchCoach"]?.body.contains("under the ring") == false)
        #expect(byID["siri"]?.body.contains("Settings → Siri & Shortcuts") == true)
        #expect(byID["reminderAnswers"]?.body.contains("Type It…") == true)
        #expect(byID["goalSetup"]?.body.contains("Guided Setup…") == true)
        #expect(byID["goalSetup"]?.macBody.contains("Go → Guided Goal Setup…") == true)
        #expect(byID["nutrientMarkers"]?.body.contains("not a diagnosis") == true)
        #expect(byID["everywhere"]?.macBody.contains("Reminders, Siri, AI, Data") == true)
        #expect(NinaTour.chapter(containing: "planFood")?.id == "coach")
        #expect(NinaTour.chapter(containing: "heroBand")?.id == "everywhere")
    }

    /// Version 12 (round 9, 1.8.0): people who finished version 11 see the one new step – the bar
    /// that names the day and meal, and Nina adding foods it doesn't know – read-only, with its own
    /// Mac text. The texts the round touched name what is there now.
    @Test func peopleWhoTookVersionElevenSeeRoundNine() throws {
        #expect(NinaTour.version >= 12)
        #expect(NinaTour.catalog.steps(newerThan: 11).map(\.id) == ["whats-new", "omniLog"] + Self.versionThirteenSteps
                + Self.fromFourteen)
        #expect(NinaTour.catalog.steps.filter { $0.since == 12 }.map(\.id) == Self.versionTwelveSteps)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        let step = try #require(byID["omniLog"])
        #expect(step.goal.isManual)
        #expect(step.macBody != step.body)
        #expect(step.body.contains("field at the bottom"))
        #expect(step.macBody.contains("⌘N"))
        #expect(step.symbol == "text.cursor")
        #expect(NinaTour.chapter(containing: "omniLog")?.id == "everywhere")
        let everywhere = NinaTour.everywhere.stepIDs
        #expect(everywhere.firstIndex(of: "omniLog") == everywhere.firstIndex(of: "askNina").map { $0 + 1 })
        #expect(byID["protein"]?.body.contains("P 17/25 g") == true)
        #expect(byID["protein"]?.macBody.contains("click") == true)
        #expect(byID["heroBand"]?.body.contains("shows what's next") == false)
        #expect(byID["heroBand"]?.macBody.contains("chevron") == false)
        #expect(byID["usualMeal"]?.body.contains("The meal you're about to have") == true)
        #expect(byID["quick"]?.body.contains("Log Food's field at the bottom") == true)
        #expect(byID["askNina"]?.body.contains("In the chat") == true)
        #expect(byID["askNina"]?.macBody.contains("In the chat") == true)
    }

    /// Version 13 (round 10, 1.9.0): people who finished version 12 see the nine new steps –
    /// read-only, each with its own Mac text – and the steps that named the old Today now name the
    /// coach card under the summary and the field at the bottom.
    @Test func peopleWhoTookVersionTwelveSeeRoundTen() throws {
        #expect(NinaTour.version >= 13)
        #expect(NinaTour.catalog.steps(newerThan: 12).map(\.id) == ["whats-new"] + Self.versionThirteenSteps + Self.fromFourteen)
        #expect(NinaTour.catalog.steps.filter { $0.since == 13 }.map(\.id) == Self.versionThirteenSteps)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        for id in Self.versionThirteenSteps {
            let step = try #require(byID[id])
            #expect(step.goal.isManual, "\(id) is read-only: the practice page can't tell a photo, a call or a score was tried")
            #expect(step.macBody != step.body, "\(id) needs its own Mac text")
        }
        #expect(NinaTour.chapter(containing: "leanCoach")?.id == "coach")
        #expect(NinaTour.chapter(containing: "nutritionScore")?.id == "coach")
        #expect(NinaTour.chapter(containing: "heraScore")?.id == "everywhere")
        let coach = NinaTour.coach.stepIDs
        #expect(coach.firstIndex(of: "nutritionScore") == coach.firstIndex(of: "yourDay").map { $0 + 1 })
        let everywhere = NinaTour.everywhere.stepIDs
        #expect(everywhere.firstIndex(of: "logField") == everywhere.firstIndex(of: "omniLog").map { $0 + 1 })
        // Where things are now: Settings rows and buttons named as built.
        #expect(byID["reviewBeforeAdding"]?.macBody.contains("Review before adding") == true)
        #expect(byID["eveningCheckIn"]?.body.contains("Settings → Check-ins with Nina") == true)
        #expect(byID["startInField"]?.body.contains("Start with the log field") == true)
        #expect(byID["heraScore"]?.body.contains("Deliver to Hera") == true)
        #expect(byID["nutritionScore"]?.macBody.contains("Show nutrition score") == true)
        #expect(byID["photoLog"]?.body.contains("No AI needed") == true)
        #expect(byID["talkToNina"]?.macBody.contains("⌘N") == true)
        for id in ["daytype", "checks", "allChecked", "weigh-in", "measure"] {
            let step = try #require(byID[id])
            #expect(step.body.contains("coach card"), "\(id) names the coach card")
            #expect(!step.body.contains("summary card"), "\(id) still names the old summary card")
            #expect(!step.macBody.contains("summary card"), "\(id) still names the old summary card on the Mac")
        }
        for id in ["heroBand", "omniLog"] {
            #expect(byID[id]?.body.contains("bar at the bottom") == false, "\(id) still names the old bar")
        }
        // The field reads "What did you eat?" now: omniLog no longer quotes the round-9 prompt (its
        // look and buttons are logField's, right after it), and says the words pick the day and meal.
        let omniLog = try #require(byID["omniLog"])
        for text in [omniLog.body, omniLog.macBody] {
            #expect(!text.contains("Yesterday's Breakfast"), "omniLog still quotes the old prompt")
            #expect(text.contains("pick the day and meal"))
        }
    }

    /// Version 14: people who finished version 13 (1.9.0) see the one new step – the evening
    /// check-in that rings like an alarm – read-only, with its own Mac text, right after the
    /// evening check-in in Everywhere.
    @Test func peopleWhoTookVersionThirteenSeeTheAlarm() throws {
        #expect(NinaTour.version >= 14)
        #expect(NinaTour.catalog.steps(newerThan: 13).map(\.id) == ["whats-new"] + Self.fromFourteen)
        #expect(NinaTour.catalog.steps.filter { $0.since == 14 }.map(\.id) == Self.versionFourteenSteps)
        let step = try #require(NinaTour.catalog.steps.first { $0.id == "checkInAlarm" })
        #expect(step.goal.isManual, "read-only: the practice page has no alarm")
        #expect(step.macBody != step.body)
        // Named as built: the Settings row, Talk to Nina, silent and Focus, the watch.
        #expect(step.body.contains("Settings → Check-ins with Nina → Ring like an alarm"))
        #expect(step.body.contains("silent") && step.body.contains("Focus") && step.body.contains("Apple Watch"))
        #expect(step.body.contains("Talk to Nina"))
        #expect(step.macBody.contains("iPhone or iPad"))
        #expect(NinaTour.chapter(containing: "checkInAlarm")?.id == "everywhere")
        let everywhere = NinaTour.everywhere.stepIDs
        #expect(everywhere.firstIndex(of: "checkInAlarm") == everywhere.firstIndex(of: "eveningCheckIn").map { $0 + 1 })
    }

    /// Version 15 (round 11): people who finished version 14 see the four new steps – read-only,
    /// each with its own Mac text – placed next to what they extend in the chapters.
    @Test func peopleWhoTookVersionFourteenSeeRoundEleven() throws {
        #expect(NinaTour.version == 15)
        #expect(NinaTour.catalog.steps(newerThan: 14).map(\.id) == ["whats-new"] + Self.versionFifteenSteps + ["finish"])
        #expect(NinaTour.catalog.steps(newerThan: 15).isEmpty)
        #expect(NinaTour.catalog.steps.filter { $0.since == 15 }.map(\.id) == Self.versionFifteenSteps)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        for id in Self.versionFifteenSteps {
            let step = try #require(byID[id])
            #expect(step.goal.isManual, "\(id) is read-only")
            #expect(step.macBody != step.body, "\(id) needs its own Mac text")
        }
        #expect(byID["ninaRemembers"]?.body.contains("Settings → AI → What Nina Remembers") == true)
        #expect(byID["scoreVariety"]?.body.contains("Vitamins & minerals") == true)
        #expect(byID["talkInAskNina"]?.macBody.contains("⌘J") == true)
        let everywhere = NinaTour.everywhere.stepIDs
        let coach = NinaTour.coach.stepIDs
        #expect(everywhere.firstIndex(of: "talkInAskNina") == everywhere.firstIndex(of: "talkToNina").map { $0 + 1 })
        #expect(everywhere.firstIndex(of: "foldMeals") == everywhere.firstIndex(of: "usualMeal").map { $0 + 1 })
        #expect(everywhere.firstIndex(of: "ninaRemembers") == everywhere.firstIndex(of: "aiSummaries").map { $0 + 1 })
        #expect(coach.firstIndex(of: "scoreVariety") == coach.firstIndex(of: "nutritionScore").map { $0 + 1 })
    }

    /// Version 9 (round 6, 1.5.0): people who finished version 8 (1.4.0) see just the redesign's four
    /// steps – each read-only, with its own Mac text, naming where the thing now is.
    @Test func peopleWhoTookVersionEightSeeTheRedesign() throws {
        let ids = NinaTour.catalog.steps(newerThan: 8).map(\.id)
        var expected: [String] = ["whats-new"] + Self.versionNineSteps + Self.versionTenSteps
        expected += Self.versionElevenSteps + Self.versionTwelveSteps + Self.versionThirteenSteps + Self.fromFourteen
        #expect(ids == expected)
        #expect(NinaTour.catalog.steps.filter { $0.since == 9 }.map(\.id) == Self.versionNineSteps)
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        for id in Self.versionNineSteps {
            let step = try #require(byID[id])
            #expect(step.goal.isManual, "\(id) is read-only: the practice page has no suggestions, bottom bar or menu bar")
            #expect(step.macBody != step.body, "\(id) needs its own Mac text")
        }
        #expect(byID["undoBar"]?.body.contains("right above the field") == true)
        #expect(byID["undoBar"]?.macBody.contains("⌘Z") == true)
        #expect(byID["allChecked"]?.body.contains("All done today") == true)
        #expect(byID["menubarChecks"]?.macBody.contains("Today's Checks") == true)
        // The checks moved from the strip under the summary into the card.
        for id in ["checks", "weigh-in", "measure"] {
            let step = try #require(byID[id])
            #expect(!step.body.contains("strip"), "\(id) still points to the old checks strip")
            #expect(!step.macBody.contains("in the strip"), "\(id) still points Mac people to the old checks strip")
            #expect(step.body.contains("coach card"), "\(id) names where the checks are now")
        }
        // Planned entries are no longer dimmed: a dashed circle leads them.
        #expect(byID["plan"]?.body.contains("dashed circle") == true)
        #expect(byID["plan"]?.body.contains("Dimmed") == false)
    }

    @Test func firstRunHasEverythingInOrder() {
        let everything = NinaTour.catalog.steps(newerThan: 0).map(\.id)
        #expect(everything.first == "welcome")
        #expect(everything.last == "finish")
        #expect(everything.contains("daytype"))
        for id in Self.versionFourSteps { #expect(everything.contains(id)) }
        // The coach steps come after the diary steps, the version 4 steps after the check-in, and
        // all of them before "everywhere".
        let water = everything.firstIndex(of: "water") ?? 0
        let daytype = everything.firstIndex(of: "daytype") ?? 0
        let checkin = everything.firstIndex(of: "checkin") ?? 0
        let photos = everything.firstIndex(of: "photos") ?? 0
        let history = everything.firstIndex(of: "history") ?? 0
        let thalia = everything.firstIndex(of: "thalia") ?? 0
        let backup = everything.firstIndex(of: "backup") ?? 0
        let everywhere = everything.firstIndex(of: "everywhere") ?? 0
        #expect(water < daytype)
        #expect(daytype < checkin)
        #expect(checkin < photos)
        #expect(photos < history)
        #expect(history < thalia)
        #expect(thalia < backup)
        #expect(backup < everywhere)
        // Version 6 steps sit next to their topic: recents after the logging steps, day types in
        // Plan after planning ahead, the watch's Health numbers after the watch coach, the rest
        // before "everywhere".
        func at(_ id: String) -> Int { everything.firstIndex(of: id) ?? -1 }
        #expect(at("quick") < at("recentsPerMeal") && at("recentsPerMeal") < at("undo"))
        #expect(at("plan-ahead") < at("planDayTypes") && at("planDayTypes") < at("checks"))
        #expect(at("watchCoach") < at("watchHealth") && at("watchHealth") < at("healthBody"))
        #expect(backup < at("autobackup") && at("autobackup") < at("coachWidget"))
        #expect(at("coachWidget") < at("menubar") && at("menubar") < everywhere)
        // Version 11 runs as one block before "everywhere", Siri with it.
        #expect(at("thaliaChecks") < at("heroBand") && at("siri") < everywhere)
    }

    @Test func coachStepsTickOff() {
        var page = NinaTourSnapshot()
        page.dayType = "rest"

        var dayType = TourProgress(steps: NinaTour.catalog.allSteps, start: page, startAt: "daytype")
        page.dayType = "tennis"
        let picked = dayType.observe(page)
        #expect(picked)

        var ahead = TourProgress(steps: NinaTour.catalog.allSteps, start: page, startAt: "plan-ahead")
        let unchanged = ahead.observe(page)
        page.plannedDayTypes = 1
        let planned = ahead.observe(page)
        #expect(!unchanged)
        #expect(planned)

        var checks = TourProgress(steps: NinaTour.catalog.allSteps, start: page, startAt: "checks")
        page.checksDone = 1
        let ticked = checks.observe(page)
        #expect(ticked)

        var weighIn = TourProgress(steps: NinaTour.catalog.allSteps, start: page, startAt: "weigh-in")
        page.weighIns = 9
        let weighed = weighIn.observe(page)
        #expect(weighed)

        var measure = TourProgress(steps: NinaTour.catalog.allSteps, start: page, startAt: "measure")
        page.measureCount = 3
        let saved = measure.observe(page)
        #expect(saved)
    }

    /// On iPhone and iPad the + at the top of Today opens Log Food; Create… (weight, measurements,
    /// import …) lives in the ⋯ menu. On the Mac the toolbar's + is Log Food too, next to Create.
    /// The texts must name the path that really exists.
    @Test func iPhoneTextsUseTheMoreMenuForCreate() {
        for step in NinaTour.catalog.allSteps {
            #expect(!step.body.contains("+ →"), "\(step.id) sends people to + for Create")
            #expect(!step.macBody.contains("+ →"), "\(step.id) sends Mac people to + for Create")
        }
        let byID = Dictionary(uniqueKeysWithValues: NinaTour.catalog.allSteps.map { ($0.id, $0) })
        #expect(byID["create"]?.body.contains("⋯ at the top, then Create…") == true)
        #expect(byID["setup-ai"]?.body.contains("⋯ → Create… → Import My Data") == true)
        #expect(byID["weigh-in"]?.body.contains("⋯ → Create… → Weight") == true)
        #expect(byID["measure"]?.body.contains("⋯ → Create… → Measurements") == true)
        // The Mac has its own Create button in the toolbar and the File menu.
        #expect(byID["create"]?.macBody.contains("Click Create in the toolbar") == true)
        #expect(byID["setup-ai"]?.macBody.contains("Create → Import My Data") == true)
        #expect(byID["measure"]?.macBody.contains("File → Log Measurements… (⇧⌘M)") == true)
        // ⌥⌘M is the Mac's Minimize All.
        for step in NinaTour.catalog.allSteps { #expect(!step.macBody.contains("⌥⌘M"), "\(step.id) names ⌥⌘M") }
        // Version 4: the history import sits under Import My Data's Body format, photos on the body page.
        #expect(byID["history"]?.body.contains("⋯ → Create… → Import My Data → Body") == true)
        #expect(byID["history"]?.macBody.contains("File → Import & Export… (⇧⌘I) → Body") == true)
        #expect(byID["photos"]?.body.contains("Progress → Body → Photos") == true)
        #expect(byID["photos"]?.macBody.contains("Body → Photos → Add Photos") == true)
        // The Mac Settings window: Goals and My Plan as they are named there; Apple Health is iPhone only.
        #expect(byID["everywhere"]?.macBody.contains("Settings (⌘,) has a tab for each topic: General, Goals, My Plan") == true)
        #expect(byID["everywhere"]?.macBody.contains("Apple Health") == false)
    }

    @Test func readOnlyStepsSayContinue() {
        for id in ["protein", "progress", "checkin"] + Self.versionFourSteps + Self.versionFiveSteps + Self.versionSixSteps {
            let progress = TourProgress(steps: NinaTour.catalog.allSteps, start: NinaTourSnapshot(), startAt: id)
            #expect(progress.step?.id == id)
            #expect(progress.primaryTitle == "Continue")
        }
    }
}
