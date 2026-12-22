import SwiftUI
import NinaCore
#if os(macOS)
import AppKit
#endif

// Handoff between iPhone, iPad and Mac (same Apple Account, Handoff on): the day Today shows, and
// a quick add being typed in the log sheet ("2 eggs and a toast"), continue on the other device –
// its Dock (Mac) or app switcher (iPhone, iPad) offers Nina. The other device opens that day, or
// the log sheet with the text typed in. Only the day and the text travel, never the diary itself;
// nothing is offered from the demo or the tour's practice page.
// Info.plist (iOS and macOS): NSUserActivityTypes = $(APP_BUNDLE_ID).day, $(APP_BUNDLE_ID).log.

enum NinaActivity {
    /// Today on a day ("day": 2030-03-14).
    static var dayType: String { prefix + "day" }
    /// The log sheet with text typed ("text", "meal", "day").
    static var logType: String { prefix + "log" }

    private static var prefix: String { (Bundle.main.bundleIdentifier ?? "at.binisoft.nina") + "." }

    /// The link an activity continues with; nil for one Nina doesn't know.
    static func link(_ activity: NSUserActivity) -> NinaLink? {
        let info = activity.userInfo ?? [:]
        let day = (info["day"] as? String).flatMap { DayKey($0) }
        switch activity.activityType {
        case dayType:
            return .today(day: day)
        case logType:
            let text = (info["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return .add(meal: info["meal"] as? String, day: day, text: text?.isEmpty == false ? text : nil)
        default:
            return nil
        }
    }
}

/// Offers the day Today shows to the other devices (`.handoffDay(day)` on Today).
private struct HandoffDayModifier: ViewModifier {
    @Environment(AppModel.self) private var app
    let day: DayKey

    func body(content: Content) -> some View {
        content.userActivity(NinaActivity.dayType, isActive: app.offersHandoff) { (activity: NSUserActivity) in
            activity.title = "Nina – \(Fmt.dayTitle(day, today: app.today))"
            activity.userInfo = ["day": day.rawValue]
            activity.isEligibleForHandoff = true
            activity.isEligibleForSearch = false
            activity.needsSave = true
        }
    }
}

/// Offers what is being typed in the log sheet (`.handoffLog(text:meal:day:)`): only while there
/// is text.
private struct HandoffLogModifier: ViewModifier {
    @Environment(AppModel.self) private var app
    let text: String
    let meal: String?
    let day: DayKey

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    func body(content: Content) -> some View {
        content.userActivity(NinaActivity.logType, isActive: app.offersHandoff && !typed.isEmpty) { (activity: NSUserActivity) in
            activity.title = "Log Food in Nina"
            var info: [String: String] = ["text": typed, "day": day.rawValue]
            if let meal { info["meal"] = meal }
            activity.userInfo = info
            activity.isEligibleForHandoff = true
            activity.isEligibleForSearch = false
            activity.needsSave = true
        }
    }
}

/// Takes the activities another device handed over (RootView): the day, or the log sheet with
/// the text. On the Mac the main window comes forward first.
private struct ContinueActivitiesModifier: ViewModifier {
    @Environment(AppModel.self) private var app
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    func body(content: Content) -> some View {
        content
            .onContinueUserActivity(NinaActivity.dayType) { (activity: NSUserActivity) in continueActivity(activity) }
            .onContinueUserActivity(NinaActivity.logType) { (activity: NSUserActivity) in continueActivity(activity) }
    }

    private func continueActivity(_ activity: NSUserActivity) {
        guard app.offersHandoff, let link = NinaActivity.link(activity) else { return }
        #if os(macOS)
        MainWindow.bringForward(openWindow: openWindow)
        #endif
        app.open(link)
    }
}

extension AppModel {
    /// Handoff only for the real diary.
    var offersHandoff: Bool { !isSandbox && !launch.isDemo }
}

extension View {
    /// Today: the day it shows continues on the other devices.
    func handoffDay(_ day: DayKey) -> some View {
        modifier(HandoffDayModifier(day: day))
    }

    /// The log sheet: the text being typed continues on the other devices.
    func handoffLog(text: String, meal: String?, day: DayKey) -> some View {
        modifier(HandoffLogModifier(text: text, meal: meal, day: day))
    }

    /// RootView: takes what another device handed over.
    func continuesHandoff() -> some View {
        modifier(ContinueActivitiesModifier())
    }
}
