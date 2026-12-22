import Foundation
import SwiftUI
import NinaCore
#if os(iOS)
import UIKit
#endif

// Nina, the buddy (Unison Buddy Design System v1.0: "Your Nutrition Buddy", the soft green pear
// with two leaves holding a bowl of berries). Always the original render – the image asset
// "NinaBuddy", the square tile with its emerald backdrop, in the iPhone/iPad/Mac app only (not
// in the watch or the widgets) – never redrawn, recoloured or stretched. It shows as a tile
// (continuous corners, 22.5 % of its side, like the app icon) or a circle.
//
// States are small transforms of the same picture, never a new drawing: listening leans in (4°),
// uncertain tilts a little the other way (only in a circle, where the picture turns inside its
// outline – a tile keeps the app icon's square), thinking gets three dots while a real request runs,
// celebrating nods once (under 0.6 s) after a CONFIRMED save – a change of `celebrate` or of the
// state to .celebrating, never on appear. Everything else stands still; with Reduce Motion it all
// does (the thinking dots stay, without moving). A state that tells something is also said in
// text by the screen: the figure is decorative and hidden from VoiceOver. As a button it is named
// "Ask Nina" (`NinaBuddyButton`). The picture always renders as itself (`.original`, also in a
// toolbar, where an asset image would otherwise become a tinted template). A toolbar button shows
// only a real image as its icon – a drawn view there left Today without its Ask Nina button – so
// Today's toolbar gets the circle as one bitmap (`NinaBuddyAvatar.toolbarImage`). One Nina per
// screen: with Nina as Today's toolbar button (iPhone, iPad), Today's cards go without her
// (`BuddyPresence.showsInTodayCards`).
//
//     NinaBuddyAvatar(size: 64)                                         // About, a card
//     NinaBuddyAvatar(size: 32, state: ask.isWorking ? .thinking : .idle, shape: .circle)
//     NinaBuddyAvatar(size: 56, state: .celebrating, celebrate: savedCount)   // nods per save
//     NinaBuddyButton { app.present(.aiChat) }                          // the one way to Ask Nina
//     if BuddyPresence.current(app).showsFigure { … }                   // Settings → Nina on screen

/// What the buddy is doing (Unison's shared state list). The screen decides; the figure only shows it.
enum NinaBuddyState: String, CaseIterable, Sendable {
    case idle, listening, thinking, explaining, encouraging, celebrating, resting, uncertain, supportive

    /// The gallery's name for it.
    var title: String {
        switch self {
        case .idle: "Idle"
        case .listening: "Listening"
        case .thinking: "Thinking"
        case .explaining: "Explaining"
        case .encouraging: "Encouraging"
        case .celebrating: "Celebrating"
        case .resting: "Resting"
        case .uncertain: "Uncertain"
        case .supportive: "Supportive"
        }
    }

    /// The lean in degrees: listening leans in (Unison: at most about 4°), uncertain asks with a
    /// small tilt the other way; every other state stands upright.
    var tilt: Double {
        switch self {
        case .listening: return 4
        case .uncertain: return -2.5
        default: return 0
        }
    }
}

/// The buddy's outline.
enum NinaBuddyShape: String, CaseIterable, Sendable {
    /// A rounded square (continuous corners, 22.5 % of the side), like the app icon.
    case tile
    /// A circle (small avatars, buttons).
    case circle
}

/// Nina, the original render, at `size` points (24, 32, 48, 64 for avatars; 80–120 in cards).
/// Decorative: hidden from VoiceOver.
struct NinaBuddyAvatar: View {
    let size: CGFloat
    let state: NinaBuddyState
    let shape: NinaBuddyShape
    /// Bump it after a confirmed save: one nod (not on appear, not with Reduce Motion).
    let celebrate: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    /// The nod's dip, down and back up again.
    @State private var nodding = false

    init(size: CGFloat, state: NinaBuddyState = .idle, shape: NinaBuddyShape = .tile, celebrate: Int = 0) {
        self.size = size
        self.state = state
        self.shape = shape
        self.celebrate = celebrate
    }

    /// The image asset (the app targets only).
    static let assetName = "NinaBuddy"

    /// The tile's corner radius: 22.5 % of its side.
    static func cornerRadius(_ size: CGFloat) -> CGFloat {
        size * 0.225
    }

    /// Leaning in or out: soft in and out, no overshoot (Unison motion.standard, 240 ms).
    private static let lean = Animation.smooth(duration: 0.24)
    /// The nod: down in 0.22 s, back in 0.34 s – 0.56 s in all (Unison motion.gesture, 600 ms).
    private static let nodDown = Animation.easeOut(duration: 0.22)
    private static let nodUp = Animation.easeInOut(duration: 0.34)

    var body: some View {
        artwork
            .offset(y: nodding ? size * 0.05 : 0)
            .overlay(alignment: .bottomTrailing) {
                if state == .thinking {
                    NinaBuddyThinkingBadge(avatarSize: size)
                        .offset(x: size * 0.08, y: size * 0.08)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : Self.lean, value: state)
            .frame(width: size, height: size)
            .onChange(of: celebrate) { _, _ in
                nod()
            }
            .onChange(of: state) { old, new in
                if new == .celebrating, old != .celebrating { nod() }
            }
            .accessibilityHidden(true)
    }

    /// The lean of the state: only in a circle, where the picture turns inside the outline (around
    /// its centre, so the turned square still covers the circle). A tile stays upright – a tilted
    /// tile reads as a crooked sticker, and a picture turned inside it would show its corners.
    private var tilt: Double {
        reduceMotion || shape == .tile ? 0 : state.tilt
    }

    /// The picture, clipped to the shape, with a hairline so the tile still reads on emerald,
    /// on glass and on a dark card.
    @ViewBuilder
    private var artwork: some View {
        let image = Image(Self.assetName)
            .renderingMode(.original)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
        let hairline = max(1 / max(displayScale, 1), 0.5)
        switch shape {
        case .tile:
            let radius = Self.cornerRadius(size)
            image
                .clipShape(.rect(cornerRadius: radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.4), lineWidth: hairline)
                }
        case .circle:
            image
                .rotationEffect(.degrees(tilt))
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.4), lineWidth: hairline)
                }
        }
    }

    /// One nod: a small dip and back. Not with Reduce Motion, and not twice at once.
    private func nod() {
        guard !reduceMotion, !nodding else { return }
        withAnimation(Self.nodDown) {
            nodding = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            withAnimation(Self.nodUp) {
                nodding = false
            }
        }
    }
}

#if os(iOS)
extension NinaBuddyAvatar {
    /// The size of Nina as Today's Ask Nina button.
    static let toolbarSize: CGFloat = 28

    /// The circle as one picture, for a toolbar button's icon: the original render clipped to a
    /// circle, with its hairline, drawn once per size at the screen's scale and kept as
    /// `.alwaysOriginal` (never a tinted template). Nil without the asset.
    @MainActor static func toolbarImage(_ size: CGFloat = NinaBuddyAvatar.toolbarSize) -> UIImage? {
        if let drawn = toolbarImages[size] { return drawn }
        guard size > 0, let source = UIImage(named: assetName) else { return nil }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        let hairline: CGFloat = 1 / max(format.scale, 1)
        let drawn = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
            UIBezierPath(ovalIn: bounds).addClip()
            source.draw(in: bounds)
            let ring = UIBezierPath(ovalIn: bounds.insetBy(dx: hairline / 2, dy: hairline / 2))
            ring.lineWidth = hairline
            UIColor.white.withAlphaComponent(0.4).setStroke()
            ring.stroke()
        }
        let image = drawn.withRenderingMode(.alwaysOriginal)
        toolbarImages[size] = image
        return image
    }

    /// The drawn toolbar circles, by size.
    @MainActor private static var toolbarImages: [CGFloat: UIImage] = [:]
}
#endif

/// Three small dots on the avatar while a real request runs (Ask Nina working). They pulse one
/// after the other only while shown – still with Reduce Motion or Low Power Mode. The screen also
/// says it in text (a spinner, "Thinking…").
struct NinaBuddyThinkingBadge: View {
    let avatarSize: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var dot: CGFloat { max(3, (avatarSize * 0.07).rounded()) }

    var body: some View {
        let still = reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: dot * 0.6) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Color.primary)
                        .frame(width: dot, height: dot)
                        .opacity(still ? 0.7 : Self.dotOpacity(time, index: index))
                }
            }
            .padding(.horizontal, dot)
            .padding(.vertical, dot * 0.8)
            .background(NinaColor.card, in: .capsule)
            .overlay {
                Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
        }
        .accessibilityHidden(true)
    }

    /// A dot's opacity at a moment: a soft wave every 1.2 s, each dot a little after the one before.
    static func dotOpacity(_ time: TimeInterval, index: Int) -> Double {
        let period = 1.2
        var phase = (time / period - Double(index) * 0.18).truncatingRemainder(dividingBy: 1)
        if phase < 0 { phase += 1 }
        let wave = 0.5 - 0.5 * cos(2 * Double.pi * phase)
        return 0.3 + 0.7 * wave
    }
}

/// Nina as a button – the one visible way to the buddy on a screen (Ask Nina): the avatar as a
/// circle in a 44-pt tap area, named for VoiceOver and Voice Control.
struct NinaBuddyButton: View {
    let size: CGFloat
    let state: NinaBuddyState
    let label: String
    let action: () -> Void

    init(size: CGFloat = 32, state: NinaBuddyState = .idle, label: String = "Ask Nina", action: @escaping () -> Void) {
        self.size = size
        self.state = state
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            NinaBuddyAvatar(size: size, state: state, shape: .circle)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(Rectangle())
        }
        .ninaPressable()
        .accessibilityLabel(label)
        .help(label)
    }
}

extension BuddyPresence {
    /// Settings → Nina on screen, as the app has it now (one setting for all devices; compact
    /// until someone picks).
    @MainActor static func current(_ app: AppModel) -> BuddyPresence {
        app.settings.synced.buddyPresence
    }

    /// Today's toolbar shows Nina as its Ask Nina button: iPhone and iPad, "Use AI in Nina" on,
    /// not quiet, not the tour's practice page (✦ there), and her toolbar picture could be drawn
    /// (else ✦, and the cards keep her). The Mac has Ask Nina in its sidebar.
    @MainActor static func isOnTodayToolbar(_ app: AppModel) -> Bool {
        #if os(iOS)
        return AskNina.isOn(app) && !app.isSandbox && current(app).showsFigure
            && NinaBuddyAvatar.toolbarImage() != nil
        #else
        return false
        #endif
    }

    /// Nina in a card on Today (the first-meal invitation, Your day): the figure is shown and the
    /// toolbar doesn't already have her – one visible Nina per screen.
    @MainActor static func showsInTodayCards(_ app: AppModel) -> Bool {
        current(app).showsFigure && !isOnTodayToolbar(app)
    }
}
