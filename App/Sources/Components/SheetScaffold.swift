import SwiftUI
import BinisoftKit

// Sheets (round 6, §5.8). iPhone/iPad: an inline title, Cancel on the leading side (system glass),
// the content scrolls under a bottom action bar (`safeAreaBar`, the soft scroll edge) with the
// secondary action in `.glass` and the primary in `.glassProminent` (full width when alone).
// Mac: no floating buttons – a footer row Cancel · spacer · secondary · primary (Return).
//
//     SheetScaffold(title: "Adjust & Log",
//                   primary: SheetAction("Log · 456 kcal", symbol: "checkmark") { log() }) {
//         Form { … }
//     }
//     SheetScaffold(title: "Log Food", trailing: { mealMenu }) { … } // a trailing toolbar item
//     Form { … }.sheetActionBar(primary: SheetAction("Next: Waist") { next() },
//                               secondary: SheetAction("Back") { back() })   // own NavigationStack
//     SheetHero("Banana", subtitle: "Banane · Fruit") { CategoryBadge(category: .fruit, size: 54) }
//     StepHeader(index: 0, count: 4, title: "Your week")   // step titles in sentence case
//     NavigationStack { … }.presentationDetents([.medium, .large]).ninaEntrySheet()   // solid behind numbers

/// One button of a sheet's action bar.
struct SheetAction {
    let title: String
    let symbol: String?
    let role: ButtonRole?
    let isDisabled: Bool
    let isWorking: Bool
    /// Return presses it on iPhone and iPad with a hardware keyboard (the primary of the portion
    /// sheet, the check-in and Adjust & Log). The Mac footer's primary always has Return.
    let isDefault: Bool
    let action: () -> Void

    init(_ title: String, symbol: String? = nil, role: ButtonRole? = nil, isDisabled: Bool = false,
         isWorking: Bool = false, isDefault: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.role = role
        self.isDisabled = isDisabled
        self.isWorking = isWorking
        self.isDefault = isDefault
        self.action = action
    }
}

/// The bottom bar of a sheet. iOS: secondary (`.glass`) and primary (`.glassProminent`, full
/// width) in a `GlassEffectContainer`; `cancel` is ignored (Cancel lives in the toolbar).
/// Mac: a footer with `cancel` (Esc), the secondary (`.bordered`) and the primary
/// (`.borderedProminent`, Return).
struct SheetActionBar: View {
    let primary: SheetAction?
    let secondary: SheetAction?
    let cancel: SheetAction?

    init(primary: SheetAction?, secondary: SheetAction? = nil, cancel: SheetAction? = nil) {
        self.primary = primary
        self.secondary = secondary
        self.cancel = cancel
    }

    var body: some View {
        #if os(macOS)
        macFooter
        #else
        phoneBar
        #endif
    }

    #if os(macOS)
    private var macFooter: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: NinaSpace.m) {
                if let cancel {
                    Button(cancel.title, role: .cancel, action: cancel.action)
                        .keyboardShortcut(.cancelAction)
                }
                Spacer(minLength: 0)
                if let secondary {
                    button(secondary)
                        .buttonStyle(.bordered)
                }
                if let primary {
                    button(primary)
                        .buttonStyle(.borderedProminent)
                        .tint(NinaColor.actionFill)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, NinaSpace.xl)
            .padding(.vertical, NinaSpace.m)
        }
        .background(.bar)
    }
    #else
    /// Side by side; where both don't fit on one line (the large text sizes), stacked full width
    /// with the primary on top, so neither title is cut ("Keep a…" / "Apply…").
    private var phoneBar: some View {
        GlassEffectContainer(spacing: NinaSpace.m) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.m) {
                    if let secondary {
                        button(secondary, wide: primary == nil)
                            .ninaSecondaryAction()
                    }
                    if let primary {
                        button(primary, wide: true)
                            .ninaPrimaryAction()
                            .keyboardShortcut(primary.isDefault ? KeyboardShortcut.defaultAction : nil)
                    }
                }
                VStack(spacing: NinaSpace.s) {
                    if let primary {
                        button(primary, wide: true)
                            .ninaPrimaryAction()
                            .keyboardShortcut(primary.isDefault ? KeyboardShortcut.defaultAction : nil)
                    }
                    if let secondary {
                        button(secondary, wide: true)
                            .ninaSecondaryAction()
                    }
                }
            }
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.top, NinaSpace.s)
        .padding(.bottom, NinaSpace.xs)
    }
    #endif

    private func button(_ action: SheetAction, wide: Bool = false) -> some View {
        Button(role: action.role) {
            action.action()
        } label: {
            NinaButtonLabel(action.title, symbol: action.symbol, isWorking: action.isWorking)
                .frame(maxWidth: wide ? .infinity : nil)
        }
        .disabled(action.isDisabled || action.isWorking)
    }
}

/// Places a `SheetActionBar` at the bottom: iOS `safeAreaBar` (content scrolls under it with the
/// scroll edge effect), Mac a footer inset.
struct SheetActionBarPlacement: ViewModifier {
    let bar: SheetActionBar

    func body(content: Content) -> some View {
        #if os(macOS)
        content.safeAreaInset(edge: .bottom, spacing: 0) { bar }
        #else
        content.safeAreaBar(edge: .bottom) { bar }
        #endif
    }
}

extension View {
    /// A sheet where you type a number at medium height (weigh-in, water, an amount): a solid
    /// screen-coloured background instead of iOS 26's translucent medium sheet, so the numbers
    /// behind it don't show through the number you type (round 7). Full-height sheets are opaque
    /// already; the Mac's sheets too (no change there).
    @ViewBuilder
    func ninaEntrySheet() -> some View {
        #if os(iOS)
        self.presentationBackground(NinaColor.screen)
        #else
        self
        #endif
    }

    /// A sheet's action bar for sheets with their own NavigationStack. On the Mac pass `cancel:`
    /// and leave the toolbar's Cancel out there (`#if !os(macOS)`); `SheetScaffold` does both.
    func sheetActionBar(primary: SheetAction?, secondary: SheetAction? = nil, cancel: SheetAction? = nil) -> some View {
        modifier(SheetActionBarPlacement(bar: SheetActionBar(primary: primary, secondary: secondary, cancel: cancel)))
    }
}

/// A sheet: NavigationStack, inline title, Cancel (or `closeTitle`) leading, an optional trailing
/// toolbar item, the content and the action bar. Detents and the Mac size come from the caller's
/// presentation (`presentationDetents`) and `minWidth` / `minHeight` (`.sheetFrame`).
struct SheetScaffold<Content: View, Trailing: View>: View {
    let title: String
    let closeTitle: String
    let primary: SheetAction?
    let secondary: SheetAction?
    let onClose: (() -> Void)?
    let minWidth: CGFloat
    let minHeight: CGFloat
    let hasTrailing: Bool
    let trailing: Trailing
    let content: Content

    @Environment(\.dismiss) private var dismiss

    init(title: String, closeTitle: String = "Cancel", primary: SheetAction? = nil, secondary: SheetAction? = nil,
         onClose: (() -> Void)? = nil, minWidth: CGFloat = 520, minHeight: CGFloat = 520,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.init(stored: title, closeTitle: closeTitle, primary: primary, secondary: secondary, onClose: onClose,
                  minWidth: minWidth, minHeight: minHeight, hasTrailing: true, trailing: trailing(), content: content())
    }

    fileprivate init(stored title: String, closeTitle: String, primary: SheetAction?, secondary: SheetAction?,
                     onClose: (() -> Void)?, minWidth: CGFloat, minHeight: CGFloat, hasTrailing: Bool,
                     trailing: Trailing, content: Content) {
        self.title = title
        self.closeTitle = closeTitle
        self.primary = primary
        self.secondary = secondary
        self.onClose = onClose
        self.minWidth = minWidth
        self.minHeight = minHeight
        self.hasTrailing = hasTrailing
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(title)
                .inlineNavigationTitle()
                .toolbar { toolbar }
                .sheetActionBar(primary: primary, secondary: secondary, cancel: macCancel)
        }
        .sheetFrame(minWidth: minWidth, minHeight: minHeight)
    }

    /// The Mac's Cancel goes into the footer.
    private var macCancel: SheetAction? {
        #if os(macOS)
        return SheetAction(closeTitle, action: close)
        #else
        return nil
        #endif
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        #if !os(macOS)
        ToolbarItem(placement: .cancellationAction) {
            Button(closeTitle, action: close)
        }
        #endif
        if hasTrailing {
            ToolbarItem(placement: .primaryAction) {
                trailing
            }
        }
    }

    private func close() {
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }
}

extension SheetScaffold where Trailing == EmptyView {
    init(title: String, closeTitle: String = "Cancel", primary: SheetAction? = nil, secondary: SheetAction? = nil,
         onClose: (() -> Void)? = nil, minWidth: CGFloat = 520, minHeight: CGFloat = 520,
         @ViewBuilder content: () -> Content) {
        self.init(stored: title, closeTitle: closeTitle, primary: primary, secondary: secondary, onClose: onClose,
                  minWidth: minWidth, minHeight: minHeight, hasTrailing: false, trailing: EmptyView(), content: content())
    }
}

/// The top of a single-object sheet (Food detail, Portion, Phase review, a saved meal): a badge or
/// symbol, the name in `title2` semibold and one secondary line. Sits in the content, not in a card.
struct SheetHero<Badge: View>: View {
    let title: String
    let subtitle: String?
    let alignment: HorizontalAlignment
    let badge: Badge

    init(_ title: String, subtitle: String? = nil, alignment: HorizontalAlignment = .center, @ViewBuilder badge: () -> Badge) {
        self.title = title
        self.subtitle = subtitle
        self.alignment = alignment
        self.badge = badge()
    }

    private var textAlignment: TextAlignment { alignment == .leading ? .leading : .center }
    private var frameAlignment: Alignment { alignment == .leading ? .leading : .center }

    var body: some View {
        VStack(alignment: alignment, spacing: NinaSpace.s) {
            badge
            Text(title)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(textAlignment)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(textAlignment)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .padding(.vertical, NinaSpace.s)
    }
}

extension SheetHero where Badge == EmptyView {
    init(_ title: String, subtitle: String? = nil, alignment: HorizontalAlignment = .center) {
        self.init(title, subtitle: subtitle, alignment: alignment, badge: { EmptyView() })
    }
}

/// "Step 2 of 4" over the step's title and a bar of segmented capsules (the check-in's header,
/// reused by the AI Package, the measure pager and the tour chapters). `index` counts from 0.
struct StepHeader: View {
    let index: Int
    let count: Int
    let title: String
    let note: String?
    let info: NinaInfo?

    init(index: Int, count: Int, title: String, note: String? = nil, info: NinaInfo? = nil) {
        self.index = index
        self.count = count
        self.title = title
        self.note = note
        self.info = info
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text("Step \(index + 1) of \(count)")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            titleView
            HStack(spacing: NinaSpace.xs) {
                ForEach(0..<max(count, 1), id: \.self) { (segment: Int) in
                    Capsule()
                        .fill(segment <= index ? NinaColor.accent : Color.secondary.opacity(0.2))
                        .frame(height: 4)
                }
            }
            .accessibilityHidden(true)
            if let note {
                Label(note, systemImage: "checkmark.circle.fill")
                    .font(NinaFont.note)
                    .foregroundStyle(NinaColor.accentInk)
            }
        }
        // Not combined: the ⓘ stays a button of its own for VoiceOver.
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var titleView: some View {
        if let info {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .info(info.title, info.text)
        } else {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
        }
    }
}
