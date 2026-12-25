import SwiftUI

// Chips and pills (round 6, §5.4). Pills on cards are solid tinted capsules – glass is only for
// floating controls. Colour never stands alone: every state has a symbol and a word.
//
//     StatusPill(tone: .outside, text: "Slower than planned", symbol: "tortoise.fill")   // PaceSymbol(PaceSymbol.State.slower).symbol
//     StatusPill(tone: .outside, text: "Faster than planned", symbol: "hare.fill")
//     Menu { … } label: { DayTypeChip(emoji: "🎾", title: "Tennis", quota: "2 of 2 this week", state: .manual) }
//         .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
//     Button { tick() } label: { CheckPill(title: "Creatine", emoji: "💊", state: .done) }.buttonStyle(.plain)
//     ProteinPill(grams: 40, goal: 25)                 // "40 / 25 g ✓"
//     ProteinPill(grams: 12, goal: 35, prefix: "P")    // "P 12/35 g" (Today's meal cards)
//     FilterChip("Recent", isOn: scope == .recent) { scope = .recent }
//     NinaFlow { ForEach(items) { … } }      // wraps chips onto the next line, centred on each line
//     NinaFlow(spacing: NinaSpace.xl, alignment: .top) { StatTile(…) … }   // stat tiles: titles on one line
//     NinaPageTabs(selection: $app.foodsPage, pages: FoodsPage.allCases, title: { $0.title })  // iPhone page tabs

/// A state in a pill: the tone's symbol, a word or two, the tone's ink on its 14 % / 22 % tint.
/// Replaces `Chip(text:tint:)` for every status ("Slower than planned", "Gathering data",
/// "Current · week 4 of 15", "Done", "Planned").
struct StatusPill: View {
    let tone: NinaTone
    let text: String
    let symbol: String?

    init(tone: NinaTone, text: String, symbol: String? = nil) {
        self.tone = tone
        self.text = text
        self.symbol = symbol
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs + 1) {
            Image(systemName: symbol ?? tone.symbol)
                .imageScale(.small)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(tone.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .ninaTinted(tone.fill, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// How a day type was chosen: by hand (filled), from the schedule (outlined) or only suggested
/// ("Make it a tennis day?", dashed).
enum DayTypeChipState: Sendable {
    case manual, schedule, suggested
}

/// The day-type chip's face: emoji · name · quota · chevron, 36 pt high. Put it in a `Menu` label
/// (as `TodayCoachChip` does); it wraps at the accessibility sizes, where the quota stays only
/// when the whole chip fits on one line ("Tennis", not "Tennis · 2 / of 2 this / week").
struct DayTypeChip: View {
    let emoji: String
    let title: String
    let quota: String?
    let state: DayTypeChipState
    let showsChevron: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    init(emoji: String, title: String, quota: String? = nil, state: DayTypeChipState = .schedule, showsChevron: Bool = true) {
        self.emoji = emoji
        self.title = title
        self.quota = quota
        self.state = state
        self.showsChevron = showsChevron
    }

    private var wraps: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        if wraps, let quota, !quota.isEmpty {
            ViewThatFits(in: .horizontal) {
                face(label, lineLimit: 1)
                    .fixedSize(horizontal: true, vertical: true)
                face(Text(title), lineLimit: 3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            face(label, lineLimit: wraps ? 3 : 1)
                .fixedSize(horizontal: !wraps, vertical: true)
        }
    }

    private func face(_ text: Text, lineLimit: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs + 2) {
            if !emoji.isEmpty {
                Text(emoji)
            }
            text
                .lineLimit(lineLimit)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(NinaFont.micro.weight(.bold))
                    .accessibilityHidden(true)
            }
        }
        .font(NinaFont.pill)
        .foregroundStyle(foreground)
        .padding(.horizontal, NinaSpace.pillHorizontal)
        .padding(.vertical, NinaSpace.pillVertical)
        .frame(minHeight: NinaSpace.pillMinHeight)
        .background { background }
        .contentShape(.capsule)
    }

    /// "Tennis · 2 of 2 this week" with the quota in a lighter weight.
    private var label: Text {
        guard let quota, !quota.isEmpty else { return Text(title) }
        return Text("\(Text(title)) \(Text("· " + quota).fontWeight(.regular))")
    }

    private var foreground: Color {
        state == .manual ? Color.white : NinaColor.accentInk
    }

    @ViewBuilder
    private var background: some View {
        switch state {
        case .manual:
            Capsule().fill(NinaColor.actionFill)
        case .schedule:
            Capsule()
                .fill(NinaColor.accent.opacity(0.12))
                .overlay { Capsule().strokeBorder(NinaColor.accent, lineWidth: 1) }
        case .suggested:
            Capsule()
                .strokeBorder(NinaColor.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }
}

/// A check's state in `CheckPill`.
enum CheckPillState: Equatable, Sendable {
    case open
    /// Done: actionFill, a white ✓, the emoji and the title stay (no anonymous ✓ circle).
    case done
    /// "Not today": neutral, "–" and the title in secondary.
    case skipped
    /// Right after a weigh-in: "✓ 67.3 · avg 67.1" for a moment.
    case flash(String)
}

/// The face of one of today's checks (weigh-in, tape, daily checks), 36 pt high. Open: the
/// tone's tint (`.body` for weigh-in and tape, `.onTrack` for daily checks) with an optional
/// "overdue 3 days" line. Put it in a `Button` with `.buttonStyle(.plain)`; the ✓ changes with
/// a symbol transition, add `.sensoryFeedback(NinaHaptic.success, trigger: …)` on the button.
struct CheckPill: View {
    let title: String
    let emoji: String
    let symbol: String
    let detail: String?
    let state: CheckPillState
    let tone: NinaTone

    init(title: String, emoji: String = "", symbol: String = "", detail: String? = nil,
         state: CheckPillState = .open, tone: NinaTone = .onTrack) {
        self.title = title
        self.emoji = emoji
        self.symbol = symbol
        self.detail = detail
        self.state = state
        self.tone = tone
    }

    var body: some View {
        face
            .padding(.horizontal, NinaSpace.pillHorizontal)
            .padding(.vertical, NinaSpace.pillVertical)
            .frame(minHeight: NinaSpace.pillMinHeight)
            .background { background }
            .contentShape(.capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }

    @ViewBuilder
    private var face: some View {
        switch state {
        case .open:
            openFace
        case .done:
            doneFace(title)
        case .skipped:
            skippedFace
        case .flash(let text):
            doneFace(text)
        }
    }

    private var openFace: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            icon
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(NinaFont.pill)
                    .foregroundStyle(tone.ink)
                if let detail {
                    Text(detail)
                        .font(NinaFont.note)
                        .foregroundStyle(NinaColor.outsideInk)
                }
            }
            .lineLimit(1)
        }
    }

    private func doneFace(_ text: String) -> some View {
        HStack(spacing: NinaSpace.xs + 2) {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.bold))
                .contentTransition(.symbolEffect(.replace))
            if !emoji.isEmpty, state == .done {
                Text(emoji)
            }
            Text(text)
                .font(NinaFont.pill)
                .lineLimit(1)
        }
        .foregroundStyle(Color.white)
    }

    private var skippedFace: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            Image(systemName: "minus")
                .font(.subheadline.weight(.bold))
            Text(title)
                .font(NinaFont.pill)
                .lineLimit(1)
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var icon: some View {
        if !emoji.isEmpty {
            Text(emoji)
        } else {
            Image(systemName: symbol.isEmpty ? "circle" : symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tone.fill)
        }
    }

    @ViewBuilder
    private var background: some View {
        switch state {
        case .open:
            Capsule().fill(Color.clear).ninaTinted(tone.fill, in: Capsule())
        case .done, .flash:
            Capsule().fill(NinaColor.actionFill)
        case .skipped:
            Capsule().fill(Color.secondary.opacity(0.12))
        }
    }

    private var spoken: String {
        switch state {
        case .open: detail.map { "\(title), \($0)" } ?? title
        case .done: "\(title), done"
        case .skipped: "\(title), not today"
        case .flash(let text): text
        }
    }
}

/// A meal's protein against its per-meal rule: "40 / 25 g", with ✓ once reached. With a `prefix`
/// (round 9, Today's meal cards) it names itself: "P 12/35 g". `reached` nil: ✓ from the numbers.
/// `.environment(\.proteinPillCompact, true)` draws it a little tighter (a meal header's subtitle).
struct ProteinPill: View {
    let grams: Double
    let goal: Double
    let prefix: String?
    let reachedOverride: Bool?

    @Environment(\.proteinPillCompact) private var compact

    init(grams: Double, goal: Double, prefix: String? = nil, reached: Bool? = nil) {
        self.grams = grams
        self.goal = goal
        self.prefix = prefix
        self.reachedOverride = reached
    }

    private var reached: Bool { reachedOverride ?? (goal > 0 && grams >= goal) }

    /// "P 12/35 g" with a prefix, "40 / 25 g" without.
    private var text: String {
        if let prefix, !prefix.isEmpty {
            return "\(prefix) \(Fmt.number(grams))/\(Fmt.grams(goal))"
        }
        return "\(Fmt.number(grams)) / \(Fmt.grams(goal))"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: compact ? NinaSpace.xxs : NinaSpace.xs) {
            Text(text)
                .font(NinaFont.metricXS)
                .contentTransition(.numericText(value: grams))
                .lineLimit(1)
            if reached {
                Image(systemName: "checkmark")
                    .font(compact ? NinaFont.micro.weight(.bold) : NinaFont.label.weight(.bold))
            }
        }
        .foregroundStyle(NinaColor.proteinInk)
        .padding(.horizontal, compact ? NinaSpace.s : 10)
        .padding(.vertical, 4)
        .ninaTinted(NinaColor.protein, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Protein \(Fmt.number(grams)) of \(Fmt.grams(goal))\(reached ? ", reached" : "")")
    }
}

private struct ProteinPillCompactKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// `ProteinPill` a little tighter: 8 pt sides and a smaller ✓, so a met "P 53/25 g ✓" stays
    /// beside "3 items" in a meal card's header (`MealCardHeader`).
    var proteinPillCompact: Bool {
        get { self[ProteinPillCompactKey.self] }
        set { self[ProteinPillCompactKey.self] = newValue }
    }
}

/// A filter or scope chip: off = a neutral capsule, on = filled in the text colour (selection is
/// not an action, so not green). Scales with Dynamic Type – use a row of these instead of a
/// segmented control where text can grow (scroll the row horizontally or wrap it in `NinaFlow`).
struct FilterChip: View {
    let title: String
    let count: Int?
    let symbol: String?
    let isOn: Bool
    let action: () -> Void

    init(_ title: String, count: Int? = nil, symbol: String? = nil, isOn: Bool, action: @escaping () -> Void) {
        self.title = title
        self.count = count
        self.symbol = symbol
        self.isOn = isOn
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: NinaSpace.xs + 2) {
                if let symbol {
                    Image(systemName: symbol)
                }
                Text(title)
                if let count {
                    Text(count.formatted())
                        .font(NinaFont.metricXS)
                        .opacity(0.75)
                }
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 32)
            .foregroundStyle(isOn ? NinaColor.card : Color.primary)
            .background(isOn ? Color.primary : Color.secondary.opacity(0.12), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// Page tabs (round 7, iPhone and compact iPad): the pages of a tab – Foods | Meals & Recipes,
/// Body | Nutrition – as one capsule row that grows with the text size (a segmented control
/// doesn't, and reads grey on grey in dark mode). The chosen page is filled in `actionFill` with
/// white text; the fill slides to a newly chosen page (`NinaMotion.snappy`, a cross-fade with
/// Reduce Motion) with a selection tap. Where the row doesn't fit – the accessibility sizes – it
/// becomes a menu ("Body ⌄"). The Mac and the regular-width iPad keep their segmented pickers.
struct NinaPageTabs<Page: Hashable & Identifiable>: View {
    @Binding var selection: Page
    let pages: [Page]
    let label: String
    let title: (Page) -> String
    let symbol: (Page) -> String?

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - label: what VoiceOver calls the row ("Show").
    ///   - title: a page's name.
    ///   - symbol: an optional SF Symbol before the name.
    init(selection: Binding<Page>, pages: [Page], label: String = "Show", title: @escaping (Page) -> String,
         symbol: @escaping (Page) -> String? = { _ in nil }) {
        _selection = selection
        self.pages = pages
        self.label = label
        self.title = title
        self.symbol = symbol
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                menu
            } else {
                ViewThatFits(in: .horizontal) {
                    tabs
                    menu
                }
            }
        }
        .sensoryFeedback(NinaHaptic.selection, trigger: selection)
    }

    /// The capsules on a card-coloured track.
    private var tabs: some View {
        HStack(spacing: NinaSpace.xxs) {
            ForEach(pages) { (page: Page) in
                tab(page)
            }
        }
        .padding(NinaSpace.xxs + 1)
        .background(NinaColor.card, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func tab(_ page: Page) -> some View {
        let isSelected = page == selection
        return Button {
            choose(page)
        } label: {
            tabLabel(page, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title(page))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityInputLabels([Text(title(page))])
    }

    private func tabLabel(_ page: Page, isSelected: Bool) -> some View {
        HStack(spacing: NinaSpace.xs + 2) {
            if let name = symbol(page) {
                Image(systemName: name)
            }
            Text(title(page))
                .lineLimit(1)
        }
        .font(NinaFont.pill)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .padding(.horizontal, NinaSpace.pillHorizontal + 2)
        .frame(maxWidth: .infinity, minHeight: NinaSpace.pillMinHeight)
        .background {
            if isSelected {
                selectionFill
            }
        }
        .contentShape(.capsule)
    }

    /// The fill under the chosen page: it slides there, or fades with Reduce Motion.
    @ViewBuilder
    private var selectionFill: some View {
        if reduceMotion {
            Capsule()
                .fill(NinaColor.actionFill)
                .transition(.opacity)
        } else {
            Capsule()
                .fill(NinaColor.actionFill)
                .matchedGeometryEffect(id: "selection", in: namespace)
        }
    }

    /// "Body ⌄": the same choice as a menu where the row doesn't fit.
    private var menu: some View {
        Menu {
            Picker(label, selection: $selection) {
                ForEach(pages) { (page: Page) in
                    Text(title(page)).tag(page)
                }
            }
        } label: {
            HStack(spacing: NinaSpace.s) {
                Text(title(selection))
                    .lineLimit(2)
                Image(systemName: "chevron.down")
                    .font(NinaFont.label)
                    .accessibilityHidden(true)
            }
            .font(NinaFont.pill)
            .foregroundStyle(Color.white)
            .padding(.horizontal, NinaSpace.pillHorizontal + 4)
            .padding(.vertical, NinaSpace.pillVertical)
            .frame(minHeight: NinaSpace.pillMinHeight)
            .background(NinaColor.actionFill, in: .capsule)
            .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(label)
        .accessibilityValue(title(selection))
    }

    private func choose(_ page: Page) {
        guard page != selection else { return }
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            selection = page
        }
    }
}

extension View {
    /// A tab's page switcher under its navigation bar (an inset over the page's top edge – the
    /// large title stays sharp): `NinaPageTabs` at a compact width (iPhone, a narrow iPad window),
    /// the segmented picker at a regular width and on the Mac.
    func ninaPageBar<Page: Hashable & Identifiable>(selection: Binding<Page>, pages: [Page], label: String = "Show",
                                                    title: @escaping (Page) -> String) -> some View {
        modifier(NinaPageBar(selection: selection, pages: pages, label: label, title: title))
    }
}

/// `ninaPageBar`: page tabs or the segmented picker, in a bar over the page's top edge.
struct NinaPageBar<Page: Hashable & Identifiable>: ViewModifier {
    @Binding var selection: Page
    let pages: [Page]
    let label: String
    let title: (Page) -> String

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    init(selection: Binding<Page>, pages: [Page], label: String, title: @escaping (Page) -> String) {
        _selection = selection
        self.pages = pages
        self.label = label
        self.title = title
    }

    func body(content: Content) -> some View {
        // Only the tabs' fill slides; the page itself swaps at once, as before. An inset, not a
        // `safeAreaBar`: a bar's scroll edge effect reaches up over the large title and blurred
        // "Progress" and "Foods" at rest. iPhone and iPad: the inset stands on the page colour in
        // its own frame only, so scrolled cards go cleanly out of sight behind the tabs (the edge
        // effect alone left a sharp line half-cut by the tabs). The closure form keeps the fill
        // there: a fill that reached up under the navigation bar (`.ignoresSafeArea`, or the
        // ShapeStyle `.background(_:)`) painted over the large title. Above the inset the
        // navigation bar's own background hides scrolled cards: clear at rest (visibility left
        // automatic, so the large title stays as it is), the page colour once the page scrolls.
        content
            .animation(nil, value: selection)
            #if os(iOS)
            .toolbarBackground(NinaColor.screen, for: .navigationBar)
            #endif
            .safeAreaInset(edge: .top, spacing: 0) {
                #if os(iOS)
                switcher
                    .frame(maxWidth: .infinity)
                    .background { NinaColor.screen }
                #else
                switcher
                #endif
            }
    }

    private var isCompact: Bool {
        #if os(iOS)
        return sizeClass == .compact
        #else
        return false
        #endif
    }

    @ViewBuilder
    private var switcher: some View {
        Group {
            if isCompact {
                NinaPageTabs(selection: $selection, pages: pages, label: label, title: title)
            } else {
                Picker(label, selection: $selection) {
                    ForEach(pages) { (page: Page) in
                        Text(title(page)).tag(page)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.bottom, NinaSpace.s)
    }
}

/// Lays chips and pills out in lines, wrapping to the next line when one doesn't fit (pills
/// at the accessibility sizes, highlight chips, quick amounts). Items of different heights on one
/// line sit centred on it (a two-line "overdue" pill next to a one-line one, a glass button next
/// to a filled one, a date next to a pill); `.top` for stat tiles, whose titles share a line.
struct NinaFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    var alignment: VerticalAlignment

    init(spacing: CGFloat = NinaSpace.s, lineSpacing: CGFloat = NinaSpace.s, alignment: VerticalAlignment = .center) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
        self.alignment = alignment
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: lines.width, height: lines.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines = arrange(width: bounds.width, subviews: subviews)
        for index in subviews.indices {
            let point = lines.points[index]
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                                  anchor: .topLeading, proposal: ProposedViewSize(lines.sizes[index]))
        }
    }

    /// Each subview's top-left corner and size, and the size of the whole. A line is as tall as
    /// its items reach above and below the alignment guide (for `.center` and `.top`: its
    /// tallest item); each item sits with its guide on the line's.
    private func arrange(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], sizes: [CGSize], width: CGFloat, height: CGFloat) {
        var sizes: [CGSize] = []
        var xs: [CGFloat] = []
        var lineOf: [Int] = []
        var x: CGFloat = 0
        var line = 0
        var widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if size.width > width {
                // Wider than a whole line: it wraps its own text.
                size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if x > 0, x + size.width > width {
                x = 0
                line += 1
            }
            sizes.append(size)
            xs.append(x)
            lineOf.append(line)
            widest = max(widest, x + size.width)
            x += size.width + spacing
        }
        let lineCount = sizes.isEmpty ? 0 : line + 1
        var above = [CGFloat](repeating: 0, count: lineCount)
        var below = [CGFloat](repeating: 0, count: lineCount)
        var guides: [CGFloat] = []
        for (index, subview) in subviews.enumerated() {
            let size = sizes[index]
            let guide: CGFloat = subview.dimensions(in: ProposedViewSize(size))[alignment]
            guides.append(guide)
            let itemLine = lineOf[index]
            above[itemLine] = max(above[itemLine], guide)
            below[itemLine] = max(below[itemLine], size.height - guide)
        }
        var tops: [CGFloat] = []
        var y: CGFloat = 0
        for index in 0..<lineCount {
            tops.append(y)
            y += above[index] + below[index] + lineSpacing
        }
        let height: CGFloat = lineCount == 0 ? 0 : y - lineSpacing
        var points: [CGPoint] = []
        for index in sizes.indices {
            let itemLine = lineOf[index]
            points.append(CGPoint(x: xs[index], y: tops[itemLine] + above[itemLine] - guides[index]))
        }
        return (points, sizes, widest, height)
    }
}
