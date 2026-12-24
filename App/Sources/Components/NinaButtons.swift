import SwiftUI

// Buttons (round 6, §5.5). One prominent button per screen, in `actionFill` (white on it passes
// AA in light and dark; the kit's prominent buttons take it too, through BinisoftSurfaces.actionFill).
//
//     Button { add() } label: { NinaButtonLabel("Add · 248 kcal", symbol: "plus") }
//         .ninaPrimaryAction()                          // glass prominent (Mac: bordered prominent)
//     Button("Skip") { skip() }.ninaSecondaryAction()   // glass in action bars (Mac: bordered)
//     Button("Measure") { measure() }.ninaCardAction()  // bordered, accent text, inside cards
//     Button("Same as Last Time") { same() }.ninaLink() // borderless accent text
//     NinaIconButton("Add Water", symbol: "drop.fill") { addWater() }
//     RowAddButton("Log Banana") { log(banana) }        // ⊕ white on actionFill, 28 in 44
//     NinaStepButton(.increase, label: "Plus 0.1 kg") { step(0.1) }   // − / + with repeat and haptics
//     Button { … } label: { … }.ninaPressable()      // press physics for your own icon button (⊕, ✕, 💧)
//     Button { … } label: { … }.ninaPressable(.compact, plainOnMac: true)   // a week day, a small chip

extension View {
    /// The single primary action of a screen: `.glassProminent` in `actionFill`, large (Mac:
    /// `.borderedProminent`; add `.keyboardShortcut(.defaultAction)` in a sheet footer –
    /// `SheetActionBar` does).
    @ViewBuilder
    func ninaPrimaryAction() -> some View {
        #if os(macOS)
        self.buttonStyle(.borderedProminent).tint(NinaColor.actionFill)
        #else
        self.buttonStyle(.glassProminent).tint(NinaColor.actionFill).controlSize(.large)
        #endif
    }

    /// A secondary action next to the primary one in an action bar: `.glass` (Mac: `.bordered`).
    @ViewBuilder
    func ninaSecondaryAction() -> some View {
        #if os(macOS)
        self.buttonStyle(.bordered)
        #else
        self.buttonStyle(.glass).controlSize(.large)
        #endif
    }

    /// An action inside a card ("Measure", "Log", "Make It Tennis"): `.bordered` with accent text.
    func ninaCardAction() -> some View {
        self.buttonStyle(.bordered).tint(NinaColor.accentInk)
    }

    /// A text link ("Same as Last Time", "Show All"): borderless, accent text (≥ 4.5 : 1).
    func ninaLink() -> some View {
        self.buttonStyle(.borderless).tint(NinaColor.accent)
    }

    /// The toolbar's confirm button (Save, Done, Add – `.confirmationAction`). iOS 26 draws a text
    /// button there as tinted text on clear glass, not as a fill: it takes the accent, like Cancel
    /// beside it (6.66 : 1 on the dark glass – the brand green `actionFill` as text left 3.31). The
    /// Mac fills its default button with the tint under a white label: `actionFill` there (white
    /// on it 6.49 : 1 light, 4.72 dark; on the accent 2.35 in dark).
    @ViewBuilder
    func ninaConfirmTint() -> some View {
        #if os(macOS)
        self.tint(NinaColor.actionFill)
        #else
        self.tint(NinaColor.accent)
        #endif
    }

    /// A white label on a fill the system tints: a filled swipe action (Restore, Plan Food). It
    /// takes `actionFill`: white on it 6.49 : 1 light, 4.72 dark (on the accent, 2.35 in dark).
    func ninaFillTint() -> some View {
        self.tint(NinaColor.actionFill)
    }

    /// `NinaPressStyle` on iPhone and iPad. The Mac keeps its own click feel: `.borderless`, or
    /// `.plain` with `plainOnMac` (labels that carry their own colours, like a week day).
    @ViewBuilder
    func ninaPressable(_ size: NinaPressStyle.Size = .icon, plainOnMac: Bool = false) -> some View {
        #if os(macOS)
        if plainOnMac {
            self.buttonStyle(.plain)
        } else {
            self.buttonStyle(.borderless)
        }
        #else
        self.buttonStyle(NinaPressStyle(size))
        #endif
    }
}

/// Press physics for Nina's own tappable things (⊕, − / +, a week day, ✕, the water drop): down is
/// a short squeeze with a touch of shade (`NinaMotion.press`), up a soft spring back
/// (`NinaMotion.release`), so a tap feels like it landed. With Reduce Motion only the shade
/// changes. Like `.plain` and `.borderless`, the button keeps its own tap area in a List row.
/// Tappable cards have their own, gentler style (`NinaCardButtonStyle`).
struct NinaPressStyle: ButtonStyle {
    /// How far it squeezes: a small round icon more, a wider target less.
    enum Size: Sendable {
        /// ⊕, − / +, ✕, the water drop: 0.86.
        case icon
        /// A week day, a small chip: 0.92.
        case compact
        /// A small card you tap as a whole (the log sheet's "Your meals"): 0.96.
        case tile

        var scale: CGFloat {
            switch self {
            case .icon: 0.86
            case .compact: 0.92
            case .tile: 0.96
            }
        }
    }

    let size: Size

    init(_ size: Size = .icon) {
        self.size = size
    }

    func makeBody(configuration: Configuration) -> some View {
        NinaPressBody(label: configuration.label, isPressed: configuration.isPressed, scale: size.scale)
    }
}

/// The pressed look (a view, so it can read Reduce Motion).
private struct NinaPressBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            // Like `.plain`: no accent tint on the label, so `.secondary` inside it stays grey.
            .foregroundStyle(.primary)
            .scaleEffect(isPressed && !reduceMotion ? scale : 1)
            .opacity(isPressed ? (reduceMotion ? 0.55 : 0.85) : 1)
            .animation(animation, value: isPressed)
    }

    private var animation: Animation {
        if reduceMotion { return NinaMotion.calm }
        return isPressed ? NinaMotion.press : NinaMotion.release
    }
}

/// A button label: a leading symbol and the title ("Verb · number"); while `isWorking` a small
/// spinner takes the symbol's place and the title stays, so the button doesn't jump.
struct NinaButtonLabel: View {
    let title: String
    let symbol: String?
    let isWorking: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, symbol: String? = nil, isWorking: Bool = false) {
        self.title = title
        self.symbol = symbol
        self.isWorking = isWorking
    }

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            if isWorking {
                // A working button is disabled (SheetActionBar): the spinner takes the grey of its
                // label, so it shows on the disabled fill in light and dark.
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.secondary)
            } else if let symbol {
                Image(systemName: symbol)
            }
            // Two centred lines at the accessibility sizes rather than a cut title.
            Text(title)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }
}

/// An icon-only button: a 44 × 44 tap area, the symbol at 17 pt in `tint`, an accessibility label.
struct NinaIconButton: View {
    let label: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    init(_ label: String, symbol: String, tint: Color = NinaColor.accent, action: @escaping () -> Void) {
        self.label = label
        self.symbol = symbol
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .accessibilityInputLabels([Text(label), Text(VoiceControlName.short(label))])
    }
}

/// ⊕ at the end of a row (log sheet results, suggestions, meal cards): `plus.circle.fill`, white
/// on `actionFill`, 28 pt in a 44 pt tap area, with press physics (`NinaPressStyle`). After a tap
/// it turns into ✓ for a second (`RowAddSymbol`): the confirmation sits under the finger; the
/// haptic and the toast with Undo come from the caller as before.
struct RowAddButton: View {
    let label: String
    let action: () -> Void

    /// Taps so far: each one restarts the ✓'s second.
    @State private var taps = 0
    @State private var confirmed = false

    init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    var body: some View {
        Button {
            action()
            confirmed = true
            taps += 1
        } label: {
            RowAddSymbol(confirmed: confirmed)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(Rectangle())
        }
        .ninaPressable()
        .accessibilityLabel(label)
        // Voice Control: "Tap Add Banana", or just "Tap Add" where the row says which.
        .accessibilityInputLabels([Text(label), Text("Add")])
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(for: RowAddSymbol.confirmation)
            guard !Task.isCancelled else { return }
            confirmed = false
        }
    }
}

/// The ⊕ of `RowAddButton` and the log sheet's meal cards: `plus.circle.fill`, white on
/// `actionFill`; `confirmed` swaps it for ✓ with a symbol transition. `scales` (round 9, the
/// "Your meals" tiles): the symbol grows with the text size, up to `NinaBadge.maxScale` × `size`.
struct RowAddSymbol: View {
    var confirmed = false
    var size: CGFloat = 28
    var scales = false

    /// 1 at the default text size; grows with `.title3`.
    @ScaledMetric(relativeTo: .title3) private var scale: CGFloat = 1

    /// How long the ✓ stays after a tap.
    static let confirmation: Duration = .seconds(1)

    init(confirmed: Bool = false, size: CGFloat = 28, scales: Bool = false) {
        self.confirmed = confirmed
        self.size = size
        self.scales = scales
    }

    /// The point size drawn: `size`, or with `scales` as the text size goes, up to 1.6 × it.
    private var drawnSize: CGFloat {
        scales ? size * min(scale, NinaBadge.maxScale) : size
    }

    var body: some View {
        Image(systemName: confirmed ? "checkmark.circle.fill" : "plus.circle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color.white, NinaColor.actionFill)
            .font(.system(size: drawnSize))
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}

/// − or + for numbers: a 32 pt circle (44 pt tap area), accent symbol, repeats while held, with
/// the increase / decrease haptic.
struct NinaStepButton: View {
    enum Direction: Sendable { case decrease, increase }

    let direction: Direction
    let label: String
    let action: () -> Void

    @State private var taps = 0
    /// Disabled (`.disabled(true)` from the caller, e.g. at the smallest amount): the symbol greys out.
    @Environment(\.isEnabled) private var isEnabled

    init(_ direction: Direction, label: String, action: @escaping () -> Void) {
        self.direction = direction
        self.label = label
        self.action = action
    }

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Image(systemName: direction == .increase ? "plus" : "minus")
                .font(.body.weight(.semibold))
                // The glyph stops growing at xxxLarge: past it, it overran the 32 pt circle.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(isEnabled ? NinaColor.accent : Color.secondary.opacity(0.6))
                .frame(width: 32, height: 32)
                .background(Color.secondary.opacity(0.14), in: .circle)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.circle)
        }
        .ninaPressable()
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(direction == .increase ? NinaHaptic.increase : NinaHaptic.decrease, trigger: taps)
        .accessibilityLabel(label)
        // Voice Control: the label, or "Plus" / "Minus" as the symbol shows.
        .accessibilityInputLabels([Text(label), Text(direction == .increase ? "Plus" : "Minus")])
    }
}

/// Short names Voice Control also accepts for icon-only buttons (round 7): "Tap Favorite" for
/// "Favorite Banana", "Tap Add" for "Add Water" – the first word of the label.
enum VoiceControlName {
    /// The label's first word ("Add Water" → "Add"); the label itself when it is one word.
    static func short(_ label: String) -> String {
        label.split(separator: " ").first.map(String.init) ?? label
    }
}
