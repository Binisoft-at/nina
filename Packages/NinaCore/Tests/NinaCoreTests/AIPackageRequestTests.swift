import Foundation
import Testing
import BinisoftKitCore
@testable import NinaCore

/// What the AI should do: the quick picks and their days, days set by hand, "sent" and the words.
/// Made-up dates.
@Suite("AI Package request")
struct AIPackageRequestTests {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    /// Wednesday 9 January 2030.
    static let wednesday = DayKey(year: 2030, month: 1, day: 9)
    static let saturday = DayKey(year: 2030, month: 1, day: 12)
    static let sunday = DayKey(year: 2030, month: 1, day: 13)

    static func days(_ range: AIPackageRequest.DayRange) -> [String] { range.all.map(\.rawValue) }

    @Test func quickPicksMeanTheirDays() {
        let cal = Self.calendar
        let today = Self.wednesday
        #expect(Self.days(AIPackageRequest.Pick.fillToday.range(today: today, calendar: cal)) == ["2030-01-09"])
        #expect(Self.days(AIPackageRequest.Pick.planTomorrow.range(today: today, calendar: cal)) == ["2030-01-10"])
        #expect(Self.days(AIPackageRequest.Pick.planNextDays.range(today: today, calendar: cal)) == ["2030-01-10", "2030-01-11", "2030-01-12"])
        #expect(Self.days(AIPackageRequest.Pick.logYesterday.range(today: today, calendar: cal)) == ["2030-01-08"])
        // This week: today through Sunday; on Saturday and Sunday the week ahead too.
        #expect(AIPackageRequest.Pick.planWeek.range(today: today, calendar: cal).end.rawValue == "2030-01-13")
        #expect(AIPackageRequest.Pick.planWeek.range(today: today, calendar: cal).days == 5)
        #expect(AIPackageRequest.Pick.planWeek.range(today: Self.saturday, calendar: cal).end.rawValue == "2030-01-20")
        #expect(AIPackageRequest.Pick.planWeek.range(today: Self.sunday, calendar: cal).end.rawValue == "2030-01-20")
        #expect(AIPackageRequest.Pick.planWeek.range(today: DayKey(year: 2030, month: 1, day: 7), calendar: cal).days == 7)
        // The month and the year turn over.
        #expect(Self.days(AIPackageRequest.Pick.planNextDays.range(today: DayKey(year: 2030, month: 12, day: 30), calendar: cal))
                == ["2030-12-31", "2031-01-01", "2031-01-02"])
        #expect(AIPackageRequest.Pick.allCases.map(\.title) == ["Fill the missing meals of today", "Plan tomorrow", "Plan the next 3 days",
                                                                 "Plan this week", "Log what I ate yesterday"])
    }

    @Test func aPickFillsTheFieldButKeepsOwnWords() {
        var request = AIPackageRequest()
        #expect(!request.isActive)
        request.choose(.planNextDays)
        #expect(request.text == "Plan the next 3 days")
        #expect(request.isActive)
        request.choose(.planTomorrow)
        #expect(request.text == "Plan tomorrow", "another pick's words are replaced")
        request.text = "Plan tomorrow, vegetarian, lots of protein"
        request.choose(.planWeek)
        #expect(request.text == "Plan tomorrow, vegetarian, lots of protein", "own words stay")
        #expect(request.pick == .planWeek)
        request.text = "   \n"
        #expect(!request.isActive)
        request.clear()
        #expect(request == AIPackageRequest())
    }

    @Test func daysSetByHandStayOnTheirDates() {
        let cal = Self.calendar
        var request = AIPackageRequest(text: "Log what I ate last weekend")
        request.choose(.planTomorrow)
        request.setRange(start: DayKey(year: 2030, month: 1, day: 5), days: 2, today: Self.wednesday, calendar: cal)
        #expect(request.pick == nil)
        #expect(Self.days(request.range(today: Self.wednesday, calendar: cal)) == ["2030-01-05", "2030-01-06"])
        #expect(Self.days(request.range(today: Self.saturday, calendar: cal)) == ["2030-01-05", "2030-01-06"])
        // One to 14 days, from 30 days back to 30 ahead.
        request.setRange(start: Self.wednesday, days: 40, today: Self.wednesday, calendar: cal)
        #expect(request.days == 14)
        request.setRange(start: Self.wednesday, days: 0, today: Self.wednesday, calendar: cal)
        #expect(request.days == 1)
        request.setRange(start: DayKey(year: 2029, month: 1, day: 1), days: 1, today: Self.wednesday, calendar: cal)
        #expect(request.start?.rawValue == "2029-12-10")
        request.setRange(start: DayKey(year: 2031, month: 1, day: 1), days: 1, today: Self.wednesday, calendar: cal)
        #expect(request.start?.rawValue == "2030-02-08")
        // No start: from today.
        #expect(AIPackageRequest(text: "x", days: 2).range(today: Self.wednesday, calendar: cal).start == Self.wednesday)
    }

    @Test func sentUntilTheWordsOrTheDaysChange() {
        let cal = Self.calendar
        var request = AIPackageRequest()
        request.choose(.planTomorrow)
        #expect(!request.isSent(today: Self.wednesday, calendar: cal))
        request.sentAs = request.fingerprint(today: Self.wednesday, calendar: cal)
        #expect(request.isSent(today: Self.wednesday, calendar: cal))
        // The next day "tomorrow" is another day: it needs a new package.
        #expect(!request.isSent(today: Self.saturday, calendar: cal))
        var edited = request
        edited.text += " – no fish"
        #expect(!edited.isSent(today: Self.wednesday, calendar: cal))
        var trimmed = request
        trimmed.text += "  "
        #expect(trimmed.isSent(today: Self.wednesday, calendar: cal), "spaces at the end don't count")
        var empty = request
        empty.text = ""
        #expect(!empty.isSent(today: Self.wednesday, calendar: cal))
    }

    @Test func itIsKeptWithThePhotosAndOldFilesStillRead() throws {
        let note = AIPackageItem(kind: .meal, note: "50 g oats", added: Date(timeIntervalSince1970: 1_894_004_130), hasPhoto: false, bytes: 0)
        var request = AIPackageRequest()
        request.choose(.planNextDays)
        request.sentAs = "2030-01-10+3|Plan the next 3 days"
        let list = AIPackageList(items: [note], request: request)
        #expect(AIPackageList.decode(list.encoded()) == list)
        let manual = AIPackageList(items: [], request: AIPackageRequest(text: "Fill Sunday", start: Self.sunday, days: 1))
        #expect(AIPackageList.decode(manual.encoded()) == manual)
        // A file from before has no request; a damaged or newer one keeps what it can.
        let old = #"{"version": 1, "items": []}"#
        #expect(AIPackageList.decode(Data(old.utf8)).request == nil)
        let newer = #"{"version": 1, "items": [], "request": {"text": "Plan", "pick": "planMonth", "days": 99, "start": "soon"}}"#
        let read = try #require(AIPackageList.decode(Data(newer.utf8)).request)
        #expect(read.text == "Plan")
        #expect(read.pick == nil)
        #expect(read.start == nil)
        #expect(read.days == 14)
        let broken = #"{"version": 1, "items": [], "request": "nonsense"}"#
        #expect(AIPackageList.decode(Data(broken.utf8)).request == nil)
    }

    @Test func rangesReadPlainly() {
        let cal = Self.calendar
        let today = Self.wednesday
        func text(_ start: DayKey, _ days: Int, today: DayKey = Self.wednesday) -> String {
            AIPackageRequest.rangeText(AIPackageRequest.DayRange(start: start, days: days, calendar: cal), today: today, calendar: cal)
        }
        #expect(text(today, 1) == "Today, Wed 9 Jan")
        #expect(text(DayKey(year: 2030, month: 1, day: 10), 1) == "Tomorrow, Thu 10 Jan")
        #expect(text(DayKey(year: 2030, month: 1, day: 8), 1) == "Yesterday, Tue 8 Jan")
        #expect(text(Self.sunday, 1) == "Sun 13 Jan")
        #expect(text(DayKey(year: 2030, month: 1, day: 10), 3) == "Thu 10 – Sat 12 Jan")
        #expect(text(DayKey(year: 2030, month: 1, day: 28), 7) == "Mon 28 Jan – Sun 3 Feb")
        #expect(text(DayKey(year: 2030, month: 12, day: 30), 4, today: DayKey(year: 2030, month: 12, day: 29))
                == "Mon 30 Dec 2030 – Thu 2 Jan 2031")
        #expect(text(DayKey(year: 2029, month: 12, day: 30), 1) == "Sun 30 Dec 2029")
        #expect(AIPackageRequest.daysText(1) == "1 day")
        #expect(AIPackageRequest.daysText(3) == "3 days")
        #expect(AIPackageRequest.weekdayName(today, calendar: cal) == "Wednesday")
    }

    @Test func theMessageCarriesTheRequest() {
        let cal = Self.calendar
        var request = AIPackageRequest()
        request.choose(.planNextDays)
        #expect(AIPackage.message(appName: "Nina", request: request, today: Self.wednesday, calendar: cal)
                == "Here is my Nina AI package. My request: Plan the next 3 days. Days: Thu 10 – Sat 12 Jan. "
                + "Open README-for-AI.md in the zip and do exactly what it says. Answer with one CSV file.")
        request.text = "Plan tomorrow – what can I eat?"
        #expect(AIPackage.message(appName: "Nina", request: request, today: Self.wednesday, calendar: cal)
            .hasPrefix("Here is my Nina AI package. My request: Plan tomorrow – what can I eat? Days:"))
        // Without words: the message of photos and notes.
        #expect(AIPackage.message(appName: "Nina", request: AIPackageRequest(), today: Self.wednesday, calendar: cal)
                == AIPackage.message(appName: "Nina"))
        #expect(AIPackage.message(appName: "Nina", request: nil, today: Self.wednesday, calendar: cal) == AIPackage.message(appName: "Nina"))
    }

    @Test func theAnswerFileIsKnownByItsName() {
        #expect(AIPackage.isAnswerFile("nina-import.csv"))
        #expect(AIPackage.isAnswerFile("Nina-Import.CSV"))
        #expect(AIPackage.isAnswerFile("nina-import (1).csv"))
        #expect(AIPackage.isAnswerFile("nina-import-2.csv"))
        #expect(AIPackage.isAnswerFile("nina-import.txt"))
        #expect(AIPackage.isAnswerFile("/Users/someone/Downloads/nina-import.csv"))
        #expect(!AIPackage.isAnswerFile("nina-import-diary-2030.csv"))
        #expect(!AIPackage.isAnswerFile("Nina Diary 2030-01-09.csv"))
        #expect(!AIPackage.isAnswerFile("Clipboard"))
        #expect(!AIPackage.isAnswerFile(nil))
    }

    @Test func stepsWithARequest() {
        let cal = Self.calendar
        let today = Self.wednesday
        var request = AIPackageRequest()
        #expect(AIPackage.currentStep(items: [], request: request, today: today, calendar: cal) == 0)
        request.choose(.planTomorrow)
        #expect(AIPackage.currentStep(items: [], request: request, today: today, calendar: cal) == 1)
        #expect(AIPackage.stepNote(items: [], request: request, today: today, calendar: cal) == "Request ready")
        let photo = AIPackageItem(kind: .label, note: "", added: Date(timeIntervalSince1970: 0), hasPhoto: true, bytes: 1000)
        #expect(AIPackage.stepNote(items: [photo], request: request, today: today, calendar: cal) == "Request and 1 photo ready")
        // One "and" only.
        let note = AIPackageItem(kind: .meal, note: "Made-up usual breakfast", added: Date(timeIntervalSince1970: 0), hasPhoto: false)
        #expect(AIPackage.stepNote(items: [photo, note], request: request, today: today, calendar: cal)
                == "Request, 1 photo and 1 note ready")
        request.sentAs = request.fingerprint(today: today, calendar: cal)
        #expect(AIPackage.currentStep(items: [], request: request, today: today, calendar: cal) == 2)
        #expect(AIPackage.stepNote(items: [], request: request, today: today, calendar: cal) == "Sent – now the answer")
        // An unsent photo next to a sent request: still step 1.
        #expect(AIPackage.currentStep(items: [photo], request: request, today: today, calendar: cal) == 1)
        // The next day "tomorrow" waits again.
        #expect(AIPackage.currentStep(items: [], request: request, today: Self.saturday, calendar: cal) == 1)
        // Without a request: as before.
        #expect(AIPackage.currentStep(items: [photo], request: nil, today: today, calendar: cal) == AIPackage.currentStep(items: [photo]))
        #expect(AIPackage.stepNote(items: [photo], request: nil, today: today, calendar: cal) == AIPackage.stepNote(items: [photo]))
    }

    @Test func downloadWords() {
        #expect(AIPackage.downloadDetail(days: 3, photos: 0, notes: 0, photoBytes: 0) == "3 days")
        #expect(AIPackage.downloadDetail(days: 1, photos: 0, notes: 1, photoBytes: 0)
                == "1 day · " + AIPackage.downloadDetail(photos: 0, notes: 1, photoBytes: 0))
        #expect(AIPackage.downloadDetail(days: 0, photos: 2, notes: 0, photoBytes: 2_000_000)
                == AIPackage.downloadDetail(photos: 2, notes: 0, photoBytes: 2_000_000))
        #expect(AIPackage.downloadTitle(days: 3, photos: 0, notes: 0, photoBytes: 0) == "Download AI Package · 3 days")
    }
}
