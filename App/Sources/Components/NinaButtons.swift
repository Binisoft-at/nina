import SwiftUI

// Buttons (round 6, §5.5). One prominent button per screen, in `actionFill` (white on it passes
// AA in light and dark – the kit's primaryActionStyle tints with the accent, 2.2 : 1 in dark).
//
//     Button { add() } label: { NinaButtonLabel("Add · 248 kcal", symbol: "plus") }
//         .ninaPrimaryAction()                          // glass prominent (Mac: bordered prominent)
//     Button("Skip") { skip() }.ninaSecondaryAction()   // glass in action bars (Mac: bordered)
//     Button("Measure") { measure() }.ninaCardAction()  // bordered, accent text, inside cards
//     Button("Same as Last Time") { same() }.ninaLink() // borderless accent text
//     NinaIconButton("Add Water", symbol: "drop.fill") { addWater() }
//     RowAddButton("Log Banana") { log(banana) }        // ⊕ white on actionFill, 28 in 44
//     NinaStepButton(.increase, label: "Plus 0.1 kg") { step(0.1) }   // − / + with repeat and haptics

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
                ProgressView()
                    .controlSize(.small)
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
    }
}

/// ⊕ at the end of a row (log sheet results, suggestions, meal cards): `plus.circle.fill`, white
/// on `actionFill`, 28 pt in a 44 pt tap area.
struct RowAddButton: View {
    let label: String
    let action: () -> Void

    init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.white, NinaColor.actionFill)
                .font(.system(size: 28))
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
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
                .foregroundStyle(isEnabled ? NinaColor.accent : Color.secondary.opacity(0.6))
                .frame(width: 32, height: 32)
                .background(Color.secondary.opacity(0.14), in: .circle)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.circle)
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(direction == .increase ? NinaHaptic.increase : NinaHaptic.decrease, trigger: taps)
        .accessibilityLabel(label)
    }
}
