import SwiftUI
import StoreKit
import Observation
import BinisoftKit
import NinaCore

// Round 12: testing notes – what's open right now. On iPhone and iPad the floating button
// (`TestingOverlay`) opens the editor and the list in a window of its own above Nina; on the Mac
// the Help menu opens them in the Testing Notes window (`TestingNotesWindow`). Shown in TestFlight
// builds only (`TestingBuild`), never in the demo except its own screens.

/// A note being written or changed.
struct TestingDraft: Identifiable, Equatable {
    var note: TestingNote
    let isNew: Bool
    /// Nina's screen as it was when the note started (PNG), added once the editor is open.
    var screens: [Data] = []

    var id: UUID { note.id }

    static func == (lhs: TestingDraft, rhs: TestingDraft) -> Bool {
        lhs.note == rhs.note && lhs.isNew == rhs.isNew && lhs.screens.count == rhs.screens.count
    }
}

@MainActor
@Observable
final class TestingSession {
    static let shared = TestingSession()

    /// The editor is open with this draft.
    var draft: TestingDraft?
    /// The list is open.
    var showsList = false
    /// iPhone/iPad: the system screenshot just taken – Nina's screen at that moment, offered as a note.
    var screenshotOffer: Data?
    /// The button is on screen (iPhone/iPad; Settings → Testing; device-only).
    var showsButton: Bool {
        didSet { UserDefaults.standard.set(showsButton, forKey: Self.buttonKey) }
    }

    static let buttonKey = "nina.testing.showsButton"

    init() {
        showsButton = UserDefaults.standard.object(forKey: Self.buttonKey) as? Bool ?? true
    }

    /// A new note about the screen as it is now (`screens`: Nina's window, taken before anything opens).
    func startNote(app: AppModel, screens: [Data]) {
        let store = TestingNotesStore.current(app)
        store.prepare()
        let context = app.launch.isDemo
            ? TestingNotesDemo.context(screen: "Today tab")
            : TestingContextReader.read(app: app)
        draft = TestingDraft(note: TestingNote(created: Date(), context: context), isNew: true, screens: screens)
    }

    func edit(_ note: TestingNote) {
        draft = TestingDraft(note: note, isNew: false)
    }
}

/// Whether this is a test build (TestFlight or Xcode): then the testing notes are offered. Read once
/// per launch from the App Store's own record of the app; the last answer is kept for a launch
/// without one (before the record arrives, a TestFlight build counts as one).
@MainActor
@Observable
final class TestingBuild {
    static let shared = TestingBuild()
    static let storageKey = "nina.testing.isTestBuild"

    private(set) var isTestBuild: Bool
    @ObservationIgnored private var checked = false

    init() {
        isTestBuild = UserDefaults.standard.object(forKey: Self.storageKey) as? Bool ?? true
    }

    func check() async {
        guard !checked else { return }
        checked = true
        #if DEBUG
        isTestBuild = true
        #else
        do {
            let transaction: AppTransaction
            switch try await AppTransaction.shared {
            case .verified(let value): transaction = value
            case .unverified(let value, _): transaction = value
            }
            isTestBuild = transaction.environment != .production
            UserDefaults.standard.set(isTestBuild, forKey: Self.storageKey)
        } catch {
            AppLog.notice("Test build check: \(LogText.error(error)) – keeping \(isTestBuild)", category: "testing")
        }
        #endif
    }
}

extension AppModel {
    /// Testing notes are offered here: a test build outside the demo – or the demo's own testing
    /// screens.
    var offersTestingNotes: Bool {
        if launch.isDemo { return launch.screen?.hasPrefix("testing") == true }
        return TestingBuild.shared.isTestBuild
    }
}
