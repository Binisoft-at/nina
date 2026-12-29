#if os(iOS)
import SwiftUI
import SwiftData
import UIKit
import BinisoftKit
import NinaCore

// Round 12: the testing button on iPhone and iPad – a small round button in a window of its own
// just above Nina's, on every screen and over every sheet. Tap: a note about the screen as it is,
// with a picture of it. Long-press: all notes. Drag: to the other side or higher up (it snaps to
// the nearer side; NinaCore `TestingButtonPlace`). After a system screenshot it offers to make a
// note of it. Touches anywhere else go straight through to Nina; while its editor or list is open
// the window takes them all (and becomes key, for the keyboard).

/// The window the testing button lives in: it answers only touches on the button (and the
/// screenshot offer), or every touch while its own sheet is open.
final class TestingOverlayWindow: UIWindow {
    var activeRects: [CGRect] = []

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event) else { return nil }
        if rootViewController?.presentedViewController != nil { return hit }
        return activeRects.contains { $0.contains(point) } ? hit : nil
    }
}

/// Leaves the status bar, the home indicator and the turning of the screen to Nina's own window.
final class TestingOverlayHost<Content: View>: UIHostingController<Content> {
    private var appRoot: UIViewController? { TestingCapture.appWindow()?.rootViewController }

    override var preferredStatusBarStyle: UIStatusBarStyle { appRoot?.preferredStatusBarStyle ?? .default }
    override var prefersStatusBarHidden: Bool { appRoot?.prefersStatusBarHidden ?? false }
    override var prefersHomeIndicatorAutoHidden: Bool { appRoot?.prefersHomeIndicatorAutoHidden ?? false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { appRoot?.supportedInterfaceOrientations ?? .all }
}

@MainActor
enum TestingOverlay {
    private static var window: TestingOverlayWindow?
    private static var screenshotObserver: NSObjectProtocol?

    /// Puts the button above Nina's window (once a launch), when testing notes are offered.
    static func installIfNeeded(app: AppModel) {
        guard window == nil, app.offersTestingNotes,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        TestingNotesStore.current(app).prepare()
        let overlay = TestingOverlayWindow(windowScene: scene)
        overlay.windowLevel = .normal + 1
        overlay.backgroundColor = .clear
        let root = TestingOverlayRoot()
            .environment(app)
            .modelContainer(app.container)
            .appearanceFromSettings()
            .tint(NinaColor.accent)
        let host = TestingOverlayHost(rootView: root)
        host.view.backgroundColor = .clear
        overlay.rootViewController = host
        overlay.isHidden = false
        window = overlay
        screenshotObserver = NotificationCenter.default.addObserver(forName: UIApplication.userDidTakeScreenshotNotification,
                                                                    object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                guard TestingSession.shared.showsButton, TestingSession.shared.draft == nil else { return }
                TestingSession.shared.screenshotOffer = TestingCapture.screen()
            }
        }
        AppLog.info("Testing button on", category: "testing")
    }

    /// A new note about Nina's screen as it is now.
    static func startNote(app: AppModel) {
        let screen = TestingCapture.screen()
        TestingSession.shared.startNote(app: app, screens: screen.map { [$0] } ?? [])
    }

    static func setActiveRects(_ rects: [CGRect]) {
        window?.activeRects = rects
    }

    /// The keyboard goes to the button's window while its sheet is open, back to Nina's after.
    /// Handing it back waits one turn: called while SwiftUI is still closing a sheet that was swiped
    /// away with the keyboard up, `makeKey()` lays the sheet out again inside that update – the
    /// crash Hera's button had (exclusive access in the sheet's preferences).
    static func takeKeyboard(_ take: Bool) {
        if take {
            window?.makeKey()
            return
        }
        Task { @MainActor in
            let session = TestingSession.shared
            guard session.draft == nil, !session.showsList else { return }
            TestingCapture.appWindow()?.makeKey()
        }
    }
}

/// What the button's window shows: the button, the screenshot offer and their sheets.
private struct TestingOverlayRoot: View {
    @Environment(AppModel.self) private var app
    @State private var session = TestingSession.shared
    @State private var place = TestingButtonPlace.decode(UserDefaults.standard.data(forKey: TestingButtonPlace.storageKey))
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var buttonRect: CGRect = .zero
    @State private var offerRect: CGRect = .zero
    @State private var offerToken = 0

    static let diameter: CGFloat = 52
    static let margin: CGFloat = 10

    enum Sheet: Identifiable, Equatable {
        case editor(TestingDraft)
        case list

        var id: String {
            switch self {
            case .editor(let draft): "editor-\(draft.id.uuidString)"
            case .list: "list"
            }
        }
    }

    private var store: TestingNotesStore { TestingNotesStore.current(app) }

    private var sheet: Binding<Sheet?> {
        Binding {
            if let draft = session.draft { return .editor(draft) }
            return session.showsList ? .list : nil
        } set: { value in
            if value == nil {
                session.draft = nil
                session.showsList = false
            }
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let area = TestingButtonPlace.Area(width: proxy.size.width, height: proxy.size.height,
                                               top: 44, leading: 0, bottom: 96, trailing: 0)
            let center = place.center(in: area, diameter: Self.diameter, margin: Self.margin)
            ZStack(alignment: .topLeading) {
                Color.clear
                if session.showsButton {
                    if session.screenshotOffer != nil {
                        screenshotOffer
                            .position(x: offerX(center: center.x, width: proxy.size.width), y: max(70, center.y - 64))
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                    button
                        .position(x: center.x + dragOffset.width, y: center.y + dragOffset.height)
                        .gesture(drag(area: area, center: center))
                }
            }
            .animation(NinaMotion.snappy, value: session.screenshotOffer != nil)
        }
        .sheet(item: sheet) { item in
            switch item {
            case .editor(let draft):
                TestingNoteEditor(draft: draft, store: store, onAllNotes: {
                    session.draft = nil
                    session.showsList = true
                }) {
                    session.draft = nil
                }
                .environment(app)
            case .list:
                NavigationStack {
                    TestingNotesView(store: store, onNewNote: { TestingOverlay.startNote(app: app) },
                                     onClose: { session.showsList = false })
                }
                .environment(app)
            }
        }
        .onChange(of: session.draft != nil || session.showsList) { _, open in
            TestingOverlay.takeKeyboard(open)
        }
        .onChange(of: activeRects) { _, rects in
            TestingOverlay.setActiveRects(rects)
        }
        .onChange(of: session.screenshotOffer != nil) { _, offered in
            guard offered else { return }
            offerToken += 1
            let token = offerToken
            Task {
                try? await Task.sleep(for: .seconds(7))
                if token == offerToken { session.screenshotOffer = nil }
            }
        }
    }

    private var activeRects: [CGRect] {
        guard session.showsButton else { return [] }
        let button = buttonRect.insetBy(dx: -6, dy: -6)
        return session.screenshotOffer == nil ? [button] : [button, offerRect]
    }

    // MARK: The button

    private var button: some View {
        let waiting = store.waiting.count
        return ZStack {
            Circle()
                .fill(NinaColor.actionFill)
                .shadow(color: .black.opacity(isDragging ? 0.3 : 0.18), radius: isDragging ? 10 : 6, y: 3) // design-lint: allow floating button shadow
            Image(systemName: "text.bubble.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.white) // design-lint: allow white on actionFill
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .overlay(alignment: .topTrailing) {
            if waiting > 0 {
                Text("\(min(waiting, 99))")
                    .font(NinaFont.micro.weight(.bold))
                    .foregroundStyle(.white) // design-lint: allow white on the forest badge
                    .padding(.horizontal, NinaSpace.xs)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(NinaColor.forest, in: Capsule())
                    .overlay(Capsule().stroke(.white, lineWidth: 1.5)) // design-lint: allow badge ring
                    .offset(x: 6, y: -6)
            }
        }
        .scaleEffect(isDragging ? 1.08 : 1)
        .opacity(isDragging ? 1 : 0.94)
        .contentShape(Circle())
        .onTapGesture { TestingOverlay.startNote(app: app) }
        .onLongPressGesture(minimumDuration: 0.45) { session.showsList = true }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { buttonRect = $0 }
        .accessibilityElement()
        .accessibilityLabel("New testing note")
        .accessibilityHint(waiting > 0 ? "\(waiting) waiting. Long-press for all notes." : "Long-press for all notes.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { TestingOverlay.startNote(app: app) }
        .accessibilityAction(named: "All testing notes") { session.showsList = true }
    }

    private func drag(area: TestingButtonPlace.Area, center: (x: Double, y: Double)) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { value in
                isDragging = true
                dragOffset = value.translation
            }
            .onEnded { value in
                let dropped = TestingButtonPlace.dropped(x: center.x + value.translation.width, y: center.y + value.translation.height,
                                                          in: area, diameter: Self.diameter, margin: Self.margin)
                withAnimation(NinaMotion.snappy) {
                    place = dropped
                    dragOffset = .zero
                    isDragging = false
                }
                UserDefaults.standard.set(dropped.encoded(), forKey: TestingButtonPlace.storageKey)
            }
    }

    // MARK: After a screenshot

    private var screenshotOffer: some View {
        HStack(spacing: NinaSpace.s) {
            Button {
                let screen = session.screenshotOffer
                session.screenshotOffer = nil
                session.startNote(app: app, screens: screen.map { [$0] } ?? [])
            } label: {
                Label("Add to a testing note", systemImage: "camera.viewfinder")
                    .font(NinaFont.label)
                    .padding(.leading, NinaSpace.m)
                    .frame(minHeight: NinaSpace.hitTarget)
            }
            .buttonStyle(.plain)
            Button {
                session.screenshotOffer = nil
            } label: {
                Image(systemName: "xmark")
                    .font(NinaFont.label)
                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Not now")
        }
        .floatingGlass(cornerRadius: 22, interactive: true)
        .fixedSize()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { offerRect = $0 }
    }

    /// The offer's centre: beside the button, on the screen.
    private func offerX(center: Double, width: Double) -> Double {
        let half = 130.0
        return min(max(center, half + 8), width - half - 8)
    }
}
#endif
