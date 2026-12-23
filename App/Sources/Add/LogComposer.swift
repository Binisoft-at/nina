#if os(iOS)
import SwiftUI
import NinaCore

// Round 9 – the log sheet's field at the bottom (iPhone and iPad, `FoodPickMode.log`): one glass
// panel right above the keyboard with, top to bottom, the suggestion strip, where the food goes
// ("To 🥐 Breakfast · Yesterday ⌄" with Scan and Quick Calories, and what Return will do), and the
// field with its send button. What Return and the button do is NinaCore `OmniRoute`, worked out by
// FoodSearchView; this view only draws it. Picking an ingredient (`.pick`) and the Mac keep their
// field at the top (`LogFieldPlacement`).

/// One suggestion in the composer's strip: a food (its usual amount), the quick add's "Add 2", or
/// a way to Nina. The first one is what Return does (`isDefault`: accent outline and ↵).
struct LogStripChip: Identifiable {
    enum Look: Equatable {
        /// A food or saved meal: its emoji.
        case food(String)
        /// An action with a symbol ("checkmark.circle.fill" for Add 2, "square.and.pencil" for Create).
        case action(String)
        /// Nina logs it, or the chat: ✦ on an accent tint.
        case nina
    }

    let id: String
    let look: Look
    let title: String
    /// "1 medium · 105" after the title (secondary).
    let detail: String?
    /// The title when the long one doesn't fit ("Nina logs this").
    let short: String?
    let isDefault: Bool
    /// What VoiceOver reads: "Banana, 1 medium, 105 kilocalories".
    let spoken: String
    let action: () -> Void

    init(id: String, look: Look, title: String, detail: String? = nil, short: String? = nil, isDefault: Bool = false,
         spoken: String, action: @escaping () -> Void) {
        self.id = id
        self.look = look
        self.title = title
        self.detail = detail
        self.short = short
        self.isDefault = isDefault
        self.spoken = spoken
        self.action = action
    }
}

/// The composer: strip, destination line and field in one glass panel (`ninaGlass`,
/// `NinaRadius.card`). FoodSearchView puts it in a bottom `safeAreaBar` while no page is pushed.
struct LogComposer<Destination: View>: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let placeholder: String
    let route: OmniRoute
    /// The strip's suggestions, the Return default first.
    let chips: [LogStripChip]
    /// "✦ Nina": sends the text to Nina whatever was found (nil without Nina, or when Nina is what
    /// Return does anyway).
    let ninaChip: LogStripChip?
    /// False at the accessibility sizes and in a short sheet: the list carries the suggestions.
    let showsStrip: Bool
    /// "Return adds Banana", "Nina adds “Zwetschkenfleck”" (one secondary line), nil when empty.
    let hint: String?
    /// Waiting for the food library's first build: a spinner on the send button.
    let isWaiting: Bool
    /// Grows when the words in the text moved the day or meal: the destination line flashes once.
    let flash: Int
    /// VoiceOver's hint on the field: "To yesterday's Breakfast".
    let fieldHint: String
    let send: () -> Void
    /// ↑ (-1) and ↓ (+1) from an iPad's keyboard while the field has focus: the highlighted result.
    let move: (Int) -> Void
    let destination: Destination

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var flashing = false

    init(text: Binding<String>, focus: FocusState<Bool>.Binding, placeholder: String, route: OmniRoute,
         chips: [LogStripChip], ninaChip: LogStripChip?, showsStrip: Bool, hint: String?, isWaiting: Bool, flash: Int,
         fieldHint: String, send: @escaping () -> Void, move: @escaping (Int) -> Void,
         @ViewBuilder destination: () -> Destination) {
        _text = text
        self.focus = focus
        self.placeholder = placeholder
        self.route = route
        self.chips = chips
        self.ninaChip = ninaChip
        self.showsStrip = showsStrip
        self.hint = hint
        self.isWaiting = isWaiting
        self.flash = flash
        self.fieldHint = fieldHint
        self.send = send
        self.move = move
        self.destination = destination()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            if showsStrip, !chips.isEmpty || ninaChip != nil {
                strip
            }
            destinationLine
            fieldRow
        }
        .padding(.horizontal, NinaSpace.s)
        .padding(.vertical, NinaSpace.s)
        .ninaGlass(in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        // 16 pt from the edges, like the cards and section headers above it.
        .padding(.horizontal, NinaSpace.l)
        .padding(.bottom, NinaSpace.xs)
        .sensoryFeedback(NinaHaptic.selection, trigger: flash)
        .onChange(of: flash) { _, _ in flashOnce() }
        .onChange(of: text) { _, value in catchReturn(value) }
    }

    // MARK: Strip

    /// 3 → 2 → 1 suggestions, whichever fits whole (a chip is never cut), the "✦ Nina" chip last.
    private var strip: some View {
        ViewThatFits(in: .horizontal) {
            chipRow(3, withNina: true, compact: false)
            chipRow(2, withNina: true, compact: false)
            chipRow(1, withNina: true, compact: false)
            chipRow(1, withNina: true, compact: true)
            chipRow(1, withNina: false, compact: true)
        }
        .frame(minHeight: NinaSpace.hitTarget)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggestions")
    }

    private func chipRow(_ count: Int, withNina: Bool, compact: Bool) -> some View {
        HStack(spacing: NinaSpace.s) {
            ForEach(Array(chips.prefix(count))) { (chip: LogStripChip) in
                LogStripChipView(chip: chip, compact: compact)
            }
            if withNina, let ninaChip {
                LogStripChipView(chip: ninaChip, compact: compact)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: Destination

    /// The meal menu with the day and the tools (from FoodSearchView), then what Return will do.
    private var destinationLine: some View {
        VStack(alignment: .leading, spacing: 0) {
            destination
            if let hint {
                Text(hint)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.bottom, NinaSpace.xxs)
                    .accessibilityLabel(hint)
            }
        }
        .padding(.horizontal, NinaSpace.xs)
        .background {
            if flashing {
                Color.clear
                    .ninaTinted(NinaColor.accent, in: RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous))
            }
        }
    }

    /// A moment of accent behind the destination: the day or meal just changed from the words.
    private func flashOnce() {
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) { flashing = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) { flashing = false }
        }
    }

    // MARK: Field

    private var fieldRow: some View {
        HStack(alignment: .bottom, spacing: NinaSpace.s) {
            HStack(alignment: .bottom, spacing: 0) {
                // The prompt only sizes the field; the placeholder is drawn over it in
                // `NinaColor.placeholder` (as NumberEntry does): the system's placeholder grey is too
                // faint on the card, and a style on the prompt only dims that grey further.
                TextField("Log food", text: $text, prompt: Text(placeholder).foregroundStyle(Color.clear), axis: .vertical)
                    // Three lines at most at the accessibility sizes: the list above keeps room.
                    .lineLimit(fieldLines)
                    .textFieldStyle(.plain)
                    .font(NinaFont.row)
                    .overlay(alignment: .topLeading) { placeholderOverlay }
                    .focused(focus)
                    .submitLabel(.send)
                    .onSubmit(send)
                    // An iPad's keyboard: Return and Shift-Return send – the field never takes a
                    // new line (⌘Return adds the highlighted result, the sheet's own shortcut);
                    // ↑ and ↓ move through the results.
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.command) { return .ignored }
                        send()
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        move(-1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        move(1)
                        return .handled
                    }
                    .padding(.vertical, NinaSpace.s + 3)
                    .padding(.leading, NinaSpace.m)
                    .padding(.trailing, text.isEmpty ? NinaSpace.m : 0)
                    .accessibilityLabel("Log food")
                    .accessibilityHint(fieldHint)
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Clear")
                }
            }
            .frame(minHeight: NinaSpace.hitTarget)
            .background(NinaColor.card, in: .rect(cornerRadius: NinaSpace.hitTarget / 2, style: .continuous))
            sendButton
        }
    }

    /// The field grows to four lines, three at the accessibility sizes.
    private var fieldLines: ClosedRange<Int> {
        typeSize.isAccessibilitySize ? 1...3 : 1...4
    }

    /// "Food, a meal, or tell Nina" where the clear prompt sits while the field is empty (same font,
    /// wrapping like the prompt); taps go through to the field, and VoiceOver reads the prompt.
    @ViewBuilder
    private var placeholderOverlay: some View {
        if text.isEmpty {
            Text(placeholder)
                .font(NinaFont.row)
                .foregroundStyle(NinaColor.placeholder)
                .lineLimit(fieldLines.upperBound)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// ↑ to search and log, ✓ for a quick add, ✦ for Nina, ＋ to create – white on a plain
    /// `actionFill` circle (the panel is the glass: never glass on glass); a spinner while the food
    /// library is still on its way.
    private var sendButton: some View {
        let isOff = route == OmniRoute.none
        return Button(action: send) {
            ZStack {
                Circle()
                    .fill(NinaColor.actionFill)
                if isWaiting {
                    ProgressView()
                        .tint(Color.white)
                } else {
                    Image(systemName: route.symbol)
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
            .opacity(isOff ? 0.4 : 1)
            .contentShape(.circle)
        }
        .ninaPressable()
        .disabled(isOff)
        .accessibilityLabel(route.title)
    }

    /// A Return the field typed as a new line (a software keyboard in a field that grows): sent.
    private func catchReturn(_ value: String) {
        guard value.last?.isNewline == true else { return }
        var trimmed = value
        while trimmed.last?.isNewline == true { trimmed.removeLast() }
        text = trimmed
        send()
    }
}

/// One chip of the strip: "🍌 Banana · 1 medium · 105 ↵". Its size never shrinks below what it
/// needs (`ViewThatFits` drops chips instead); the compact form drops the detail.
private struct LogStripChipView: View {
    let chip: LogStripChip
    let compact: Bool

    var body: some View {
        Button(action: chip.action) {
            HStack(spacing: NinaSpace.xs + 2) {
                leading
                Text(compact ? (chip.short ?? chip.title) : chip.title)
                    .font(NinaFont.pill)
                    .foregroundStyle(isNina ? NinaColor.accentInk : Color.primary)
                if !compact, let detail = chip.detail {
                    // "Add 3 · 336 kcal": the dot keeps the count and the kcal apart.
                    Text("\u{00B7} " + detail)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                }
                if chip.isDefault {
                    Image(systemName: "return")
                        .font(NinaFont.note.weight(.bold))
                        .foregroundStyle(isNina ? NinaColor.accentInk : NinaColor.accent)
                        .accessibilityHidden(true)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, NinaSpace.pillHorizontal)
            .frame(minHeight: NinaSpace.pillMinHeight)
            .background { fill }
            .overlay {
                if chip.isDefault {
                    Capsule()
                        .strokeBorder(NinaColor.accent, lineWidth: 1.5)
                }
            }
            .frame(minHeight: NinaSpace.hitTarget)
            .contentShape(.capsule)
        }
        .ninaPressable(.compact)
        .accessibilityLabel(chip.spoken)
        .accessibilityHint(chip.isDefault ? "Return does this too" : "")
    }

    private var isNina: Bool { chip.look == .nina }

    @ViewBuilder
    private var leading: some View {
        switch chip.look {
        case .food(let emoji):
            Text(emoji)
                .font(NinaFont.pill)
                .accessibilityHidden(true)
        case .action(let symbol):
            Image(systemName: symbol)
                .font(NinaFont.pill)
                .foregroundStyle(NinaColor.accent)
                .accessibilityHidden(true)
        case .nina:
            Image(systemName: "sparkles")
                .font(NinaFont.pill)
                .foregroundStyle(NinaColor.accentInk)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var fill: some View {
        if isNina {
            Color.clear
                .ninaTinted(NinaColor.accent, in: Capsule())
        } else {
            Capsule()
                .fill(NinaColor.card)
        }
    }
}
#endif
