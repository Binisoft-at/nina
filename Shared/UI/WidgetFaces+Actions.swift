import SwiftUI
import NinaCore
#if os(iOS) || os(watchOS)
import WidgetKit
#endif
#if os(iOS)
import AppIntents
#endif

// Buttons on the faces (round 7). On the iPhone a button runs one of the intents in
// Shared/Store/WidgetActions.swift: the app applies the tap without opening (a glass of water,
// a usual, planned food eaten, a check, Undo). The watch's faces and the Mac (which draws the
// faces only in the app's gallery) have no such intents: there the same button is a link that
// opens Nina at the right place.

/// What a widget button does.
enum WidgetFaceAction: Equatable {
    /// A glass of water (Settings → Diary → Water glass).
    case addWater
    /// The day's last glass to the trash.
    case removeWater
    /// The usual of a meal logged.
    case logItem(TodaySnapshot.QuickItem, meal: String)
    /// Planned food at a meal eaten as planned (`id`: the NextUp group; nil: all of it there).
    case eatPlanned(id: String?, meal: String, name: String, energy: Double)
    /// The Undo of the last food logged from a widget.
    case undo(UUID)

    /// Where the button goes where no intent runs: nina://water adds a glass in the app (with
    /// Undo); the others open Today or the item's log sheet.
    var fallback: URL {
        switch self {
        case .addWater: WidgetFace.url("water")
        case .logItem(let item, _): URL(string: item.link) ?? WidgetFace.url("add")
        case .removeWater, .eatPlanned, .undo: WidgetFace.url("today")
        }
    }
}

/// A button that runs a widget action (a link where none runs, see above).
struct WidgetActionButton<Label: View>: View {
    let action: WidgetFaceAction
    let label: Label

    init(_ action: WidgetFaceAction, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }

    var body: some View {
        #if os(iOS)
        intentButton
            .buttonStyle(.plain)
        #else
        Link(destination: action.fallback) {
            label
        }
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private var intentButton: some View {
        switch action {
        case .addWater:
            Button(intent: NinaWidgetAddWaterIntent()) { label }
        case .removeWater:
            Button(intent: NinaWidgetRemoveWaterIntent()) { label }
        case .logItem(let item, let meal):
            Button(intent: NinaWidgetLogItemIntent(item, meal: meal)) { label }
        case .eatPlanned(let id, let meal, let name, let energy):
            Button(intent: NinaWidgetEatPlannedIntent(plannedID: id, meal: meal, name: name, energy: energy)) { label }
        case .undo(let id):
            Button(intent: NinaWidgetUndoIntent(actionID: id)) { label }
        }
    }
    #endif
}

/// A daily check with its tick: on the iPhone a toggle that ticks it (or opens it again) without
/// opening Nina; elsewhere a link that opens Nina and ticks it (nina://check/<id>).
struct WidgetCheckToggle: View {
    let check: CoachSnapshot.Check
    let mode: WidgetFaceMode

    private var isDone: Bool { check.state == .done }

    var body: some View {
        #if os(iOS)
        Toggle(isOn: isDone, intent: NinaWidgetCheckIntent(checkID: check.id, done: !isDone)) {
            name
        }
        .toggleStyle(WidgetCheckToggleStyle(mode: mode))
        .accessibilityLabel(check.name)
        .accessibilityValue(isDone ? "Done" : "Open")
        .accessibilityHint(check.dose.isEmpty ? "" : check.dose)
        #else
        Link(destination: WidgetFace.url(CoachSnapshot.Link.check(check.id))) {
            WidgetCheckRow(isOn: isDone, mode: mode) { name }
        }
        .accessibilityLabel("\(check.name), \(isDone ? "done" : "open"). Opens Nina and ticks it.")
        #endif
    }

    private var name: some View {
        Text(mode.isFullColor ? check.label : check.name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

/// The tick and the check's name, as one tap target.
struct WidgetCheckToggleStyle: ToggleStyle {
    let mode: WidgetFaceMode

    func makeBody(configuration: Configuration) -> some View {
        WidgetCheckRow(isOn: configuration.isOn, mode: mode) {
            configuration.label
        }
    }
}

/// "○ 💊 Creatine" / "✓ 💊 Creatine".
struct WidgetCheckRow<Name: View>: View {
    let isOn: Bool
    let mode: WidgetFaceMode
    let name: Name

    init(isOn: Bool, mode: WidgetFaceMode, @ViewBuilder name: () -> Name) {
        self.isOn = isOn
        self.mode = mode
        self.name = name()
    }

    var body: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .faceAccentable()
                .contentTransition(.symbolEffect(.replace))
            name
            Spacer(minLength: 0)
        }
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }
}

/// The round button at the end of an action line: a forest glyph on lime (white never goes on
/// lime), a 30 pt disc (26 pt in a smaller target) inside a `target` pt tap area.
struct WidgetRoundGlyph: View {
    let symbol: String
    let mode: WidgetFaceMode
    var target: CGFloat = 36

    init(symbol: String, mode: WidgetFaceMode, target: CGFloat = 36) {
        self.symbol = symbol
        self.mode = mode
        self.target = target
    }

    private var disc: CGFloat { min(30, target - 6) }

    var body: some View {
        ZStack {
            Circle()
                .fill(mode.isFullColor ? ForestStyle.brand : Color.primary.opacity(0.2))
                .faceAccentable()
            Image(systemName: symbol)
                .font(.system(size: disc * 0.46, weight: .bold))
                .foregroundStyle(mode.isFullColor ? NinaColor.forest : Color.primary)
        }
        .frame(width: disc, height: disc)
        .frame(width: target, height: target)
        .contentShape(Rectangle())
    }
}

extension View {
    /// WidgetKit's `invalidatableContent()`: the part the system dims while a tap is applied (the
    /// numbers a button changes). Nothing in the app's gallery on the Mac.
    @ViewBuilder
    func faceInvalidatable() -> some View {
        #if os(iOS) || os(watchOS)
        invalidatableContent()
        #else
        self
        #endif
    }
}

// MARK: - The action line

/// The medium and large widgets' action line (NinaCore `WidgetCapsule`): the Undo of a food just
/// logged here, the weigh-in, the day's next thing with its one-tap button (✓ eaten as planned,
/// ⊕ the usual, + a glass), the next open check as a toggle, else "All done for now".
struct TodayActionCapsule: View {
    let capsule: WidgetCapsule
    let snapshot: TodaySnapshot
    let mode: WidgetFaceMode

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        content
            .padding(.leading, NinaSpace.m)
            .padding(.trailing, NinaSpace.xxs)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(mode.isFullColor ? ForestStyle.fill : Color.primary.opacity(0.12),
                        in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .faceInvalidatable()
    }

    @ViewBuilder
    private var content: some View {
        switch capsule {
        case .undo(let offer):
            HStack(spacing: NinaSpace.xs) {
                line(offer.text, nil, symbol: "checkmark.circle.fill")
                WidgetActionButton(.undo(offer.actionID)) {
                    Text("Undo")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                        .padding(.horizontal, NinaSpace.s)
                        .frame(minWidth: 44, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Undo: \(offer.text)")
            }
        case .weighIn:
            Link(destination: WidgetFace.ninaURL(NinaLink.weigh(value: nil, check: false))) {
                HStack(spacing: NinaSpace.xs) {
                    line("Weigh in", "Morning weigh-in", symbol: "scalemass")
                    WidgetRoundGlyph(symbol: "chevron.right", mode: mode)
                }
            }
            .accessibilityLabel("Weigh in. Opens Nina at the weigh-in.")
        case .next(let next):
            nextLine(next)
        case .check(let check):
            WidgetCheckToggle(check: check, mode: mode)
        case .allDone:
            line("All done for now", snapshot.nextPlanned, symbol: "checkmark.seal")
        }
    }

    @ViewBuilder
    private func nextLine(_ next: TodaySnapshot.Next) -> some View {
        let link = URL(string: next.link) ?? WidgetFace.url("today")
        switch next.kind {
        case "confirmPlanned":
            HStack(spacing: NinaSpace.xs) {
                // Beside the ✓ "Dinner · Salmon, baked + 2 more · 577 kcal" was cut after "+ 2":
                // shorter forms keep the kcal (`NextUp.subtitleForms`).
                Link(destination: link) { line(next.title, forms: next.subtitleForms, symbol: next.symbol, emoji: next.emoji) }
                WidgetActionButton(.eatPlanned(id: next.target, meal: next.meal ?? "", name: next.name ?? next.title,
                                               energy: next.energy ?? 0)) {
                    WidgetRoundGlyph(symbol: "checkmark", mode: mode)
                }
                .accessibilityLabel("Eaten as planned: \(next.subtitle ?? next.title)")
            }
        case "logUsual":
            HStack(spacing: NinaSpace.xs) {
                Link(destination: link) { line(next.title, next.subtitle, symbol: next.symbol, emoji: next.emoji) }
                if let item = WidgetCapsule.usual(of: next, in: snapshot), let meal = next.meal {
                    WidgetActionButton(.logItem(item, meal: meal)) {
                        WidgetRoundGlyph(symbol: "plus", mode: mode)
                    }
                    .accessibilityLabel("Log \(item.name), \(Fmt.number(item.energy.rounded(), decimals: 0)) kilocalories")
                }
            }
        case "water":
            HStack(spacing: NinaSpace.xs) {
                Link(destination: WidgetFace.url("today")) { line(next.title, next.subtitle, symbol: next.symbol) }
                WidgetActionButton(.addWater) {
                    WidgetRoundGlyph(symbol: "plus", mode: mode)
                }
                .accessibilityLabel("Add a glass of water, \(Fmt.number(snapshot.glass, decimals: 0)) millilitres")
            }
        default:
            Link(destination: link) {
                HStack(spacing: NinaSpace.xs) {
                    line(next.title, next.subtitle, symbol: next.symbol, emoji: next.emoji)
                    WidgetRoundGlyph(symbol: next.kind == "logMeal" ? "plus" : "chevron.right", mode: mode)
                }
            }
            .accessibilityLabel([next.title, next.subtitle].compactMap { $0 }.joined(separator: ", "))
        }
    }

    /// The emoji (full colour) or symbol, the title and a smaller second line.
    private func line(_ title: String, _ subtitle: String?, symbol: String?, emoji: String? = nil) -> some View {
        line(title, forms: subtitle.map { [$0] } ?? [], symbol: symbol, emoji: emoji)
    }

    /// The same with the second line's forms, longest first: the first that fits on the line.
    private func line(_ title: String, forms: [String], symbol: String?, emoji: String? = nil) -> some View {
        HStack(spacing: NinaSpace.xs + 2) {
            if mode.isFullColor, let emoji, !emoji.isEmpty {
                Text(emoji)
                    .font(.footnote)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let full = forms.first, !full.isEmpty {
                    if forms.count > 1 {
                        ViewThatFits(in: .horizontal) {
                            subtitleText(full)
                            subtitleText(forms[1])
                            subtitleText(forms[forms.count - 1])
                        }
                    } else {
                        subtitleText(full)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func subtitleText(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

extension WidgetFace {
    /// A `NinaLink` with the app's scheme (its own name: `url(.progress)` would be ambiguous with
    /// the coach's links).
    static func ninaURL(_ link: NinaLink) -> URL {
        link.url(scheme: AppInfo.urlScheme)
    }
}
