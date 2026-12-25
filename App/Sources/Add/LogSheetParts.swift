import SwiftUI
import BinisoftKit
import NinaCore

// Parts of the log sheet (FoodSearchView): where its context bar sits, where the food goes
// (`MealTargetMenu`, also Adjust & Log's), its Scan and Quick Calories buttons, the day picker,
// one understood line of a quick add and the "Your meals" tiles and rows. Round 9: the field at
// the bottom is `LogComposer` (LogComposer.swift), its list rows are in LogComposerRows.swift.

/// Puts the log sheet's context bar on top of the list: iPhone and iPad a `safeAreaBar` (the list
/// scrolls under it with the soft scroll edge, under the search field's drawer); the Mac an inset
/// on the bar material with a hairline.
struct LogContextBarPlacement<Bar: View>: ViewModifier {
    let bar: Bar

    func body(content: Content) -> some View {
        #if os(macOS)
        content.safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                bar
                Divider()
            }
            .background(.bar)
        }
        #else
        content.safeAreaBar(edge: .top) { bar }
        #endif
    }
}

/// What a quick-add line shows (round 9): found, found with a guessed amount ("about"), going to
/// Nina (nothing close enough was found and Nina is ready: `OmniRoute.lineIsFound`), or not found.
enum QuickLineState: Equatable {
    case found
    case guessed
    case nina
    case notFound

    /// Without a say from the log sheet: what the match itself knows.
    init(_ match: QuickMatch) {
        if !match.isResolved {
            self = .notFound
        } else {
            self = match.amountIsGuess ? .guessed : .found
        }
    }
}

/// One understood line of a quick add: the food it matched (tap for alternatives), its amount as a
/// chip – "≈ 1 serving · guessed" when Nina guessed it – and its kcal. Round 9: a line Nina will
/// look up or make says so ("✦ Nina logs it"), the loose food it found offered under "Use instead".
struct QuickMatchRow: View {
    @Binding var match: QuickMatch
    let language: FoodLanguage
    /// nil: from the match itself (`QuickLineState.init(_:)`).
    let state: QuickLineState?
    /// A food picked by hand under "Use instead": the new line's id (it counts as found then).
    let onPick: ((UUID) -> Void)?
    /// A line that found nothing: search for its words instead.
    let onSearch: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    init(match: Binding<QuickMatch>, language: FoodLanguage, state: QuickLineState? = nil,
         onPick: ((UUID) -> Void)? = nil, onSearch: @escaping (String) -> Void) {
        _match = match
        self.language = language
        self.state = state
        self.onPick = onPick
        self.onSearch = onSearch
    }

    private var shown: QuickLineState { state ?? QuickLineState(match) }

    var body: some View {
        Menu {
            menuContent
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(spoken)
        .accessibilityHint(match.food == nil ? "" : "Shows other foods it could be")
    }

    /// For a line going to Nina: the loose food it found first, then the other foods.
    private var choices: [FoodRecord] {
        guard shown == .nina, let food = match.food else { return match.alternatives }
        return [food] + match.alternatives.filter { $0.ref != food.ref }
    }

    @ViewBuilder
    private var menuContent: some View {
        if shown != .nina, let food = match.food {
            Section("Matched") {
                Text(food.displayName(language))
            }
        }
        if !choices.isEmpty {
            Section("Use instead") {
                ForEach(choices) { alternative in
                    Button(alternative.displayName(language)) { choose(alternative) }
                }
            }
        }
        if match.food == nil, !match.item.isEnergyOnly, !match.item.query.isEmpty {
            Button("Search for \u{201C}\(match.item.query)\u{201D}", systemImage: "magnifyingglass") {
                onSearch(match.item.query)
            }
        }
    }

    /// At the accessibility sizes the badge sits at the top, next to the name: centred on the tall
    /// wrapped line it dropped under the title, behind the floating Add All.
    private var label: some View {
        HStack(alignment: typeSize.isAccessibilitySize ? VerticalAlignment.top : VerticalAlignment.center,
               spacing: NinaSpace.m) {
            badge
                // The row's line starts with the name, as in the other food lists (`NinaFoodRow`),
                // not a few points into the badge (where its emoji glyph begins).
                .alignmentGuide(.listRowSeparatorLeading) { (dimensions: ViewDimensions) -> CGFloat in
                    dimensions[HorizontalAlignment.trailing] + NinaSpace.m
                }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                if typeSize.isAccessibilitySize {
                    title
                    energy
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                        title
                        Spacer(minLength: NinaSpace.s)
                        energy
                    }
                }
                amountLine
            }
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private var badge: some View {
        if shown == .nina {
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(NinaColor.accentInk)
                .frame(width: 36, height: 36)
                .ninaTinted(NinaColor.accent, in: .rect(cornerRadius: NinaRadius.badge(36), style: .continuous))
                .accessibilityHidden(true)
        } else if let food = match.food {
            CategoryBadge(category: food.category, emoji: food.emoji, size: 36)
                .accessibilityHidden(true)
        } else {
            Image(systemName: match.item.isEnergyOnly ? "bolt.circle.fill" : "questionmark.circle")
                .font(.title2)
                .foregroundStyle(match.item.isEnergyOnly ? NinaColor.outside : Color.secondary)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
        }
    }

    private var title: some View {
        Text(lineTitle)
            .font(NinaFont.row)
            .foregroundStyle(match.isResolved || shown == .nina ? Color.primary : Color.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var energy: some View {
        if match.isResolved, shown != .nina {
            MetricText(value: Fmt.energy(match.nutrients.energy, showUnit: false), unit: "kcal", font: NinaFont.metricS)
                .lineLimit(1)
                .fixedSize()
        }
    }

    /// The amount as a chip ("150 g", "≈ 1 serving" + "guessed") and the typed words it came from
    /// ("from “150 g chicken”", one line), or the typed words of a line Nina didn't find. The
    /// symbol-and-word parts are HStacks, not Labels: a Label in `NinaFlow` lost its title on iOS
    /// (a narrow, tall frame that dropped the badge beside it).
    @ViewBuilder
    private var amountLine: some View {
        if shown == .nina {
            NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.xs) {
                HStack(spacing: NinaSpace.xxs) {
                    Image(systemName: "sparkles")
                    Text("Nina logs it")
                }
                .font(NinaFont.note.weight(.semibold))
                .foregroundStyle(NinaColor.accentInk)
                .lineLimit(1)
                .fixedSize()
                if showsOrigin {
                    Text("from \u{201C}\(match.item.original)\u{201D}")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        } else if let amount = match.amountText {
            NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.xs) {
                HStack(spacing: NinaSpace.xs) {
                    Text(match.amountIsGuess ? "\u{2248} \(Fmt.amount(amount))" : Fmt.amount(amount))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, NinaSpace.s + 2)
                .padding(.vertical, NinaSpace.xs)
                .background(Color.secondary.opacity(0.12), in: .capsule)
                if match.amountIsGuess {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs) {
                        Image(systemName: "exclamationmark.circle")
                        Text("guessed – tap to check, or type it")
                    }
                    .font(NinaFont.note.weight(.semibold))
                    .foregroundStyle(NinaColor.outsideInk)
                }
                Text("from \u{201C}\(match.item.original)\u{201D}")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // The chip's own vertical padding, so the words sit level with it.
                    .padding(.vertical, NinaSpace.xs)
            }
        } else {
            Text(match.item.original)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    /// "from “…”" under a line going to Nina only when it says more than the title (the typed words
    /// had an amount): never "“Kürbiskernstangerl”" over "from “Kürbiskernstangerl”".
    private var showsOrigin: Bool {
        guard shown == .nina else { return true }
        let original = match.item.original.trimmingCharacters(in: .whitespacesAndNewlines)
        let query = match.item.query.trimmingCharacters(in: .whitespacesAndNewlines)
        return original.localizedCaseInsensitiveCompare(query) != .orderedSame
    }

    private var lineTitle: String {
        if match.item.isEnergyOnly { return match.item.query.isEmpty ? "Quick entry" : match.item.query.capitalized }
        if shown == .nina { return "\u{201C}\(match.item.query)\u{201D}" }
        return match.food?.displayName(language) ?? "\u{201C}\(match.item.query)\u{201D} – not found"
    }

    /// "Chicken breast, 150 g, 248 kilocalories, from “150 g chicken”" (and "amount guessed");
    /// a line going to Nina: "“Kürbiskernweckerl”, Nina logs it, from …".
    private var spoken: String {
        var parts = [lineTitle]
        if shown == .nina {
            parts.append("Nina logs it")
        } else {
            if let amount = match.amountText { parts.append(Fmt.amount(amount)) }
            if match.isResolved { parts.append("\(Fmt.energy(match.nutrients.energy, showUnit: false)) kilocalories") }
            if match.amountIsGuess { parts.append("amount guessed") }
        }
        if showsOrigin { parts.append("from \u{201C}\(match.item.original)\u{201D}") }
        return parts.joined(separator: ", ")
    }

    private func choose(_ food: FoodRecord) {
        var alternatives = match.alternatives.filter { $0.ref != food.ref }
        if let current = match.food, current.ref != food.ref { alternatives.insert(current, at: 0) }
        let picked = QuickMatch(item: match.item, food: food, alternatives: alternatives,
                                amount: QuickParser.amount(for: match.item, food: food), language: match.language)
        match = picked
        onPick?(picked.id)
    }
}

/// A saved meal in the log sheet's "Your meals" strip: a card of its own on the sheet's background
/// (its emoji – or its foods' badges when it has none –, the name, "456 kcal · 3 foods" and ⊕).
/// The whole card is one button that logs it, with press physics; the ⊕ turns into ✓ for a second
/// after the tap. Touch and hold (right-click) for "Adjust & Log…".
///
/// Round 9: the card's height follows its content (at least `minHeight`) and the background sits
/// on the padded content, so the text always stays inside the card. The name reserves two lines,
/// so every card in the strip is as tall as the others; the detail is one line – the longest of
/// `detail` that fits (`SavedMealCardText.details`), never cut mid-word.
struct SavedMealTile: View {
    let name: String
    let symbol: String
    /// The foods' badges of a meal without an emoji of its own (else empty: the symbol).
    let badges: [SavedMealBadges.Badge]
    /// Longest first: "315 kcal · 1 serving (350 g)", "315 kcal · 350 g", "315 kcal".
    let detail: [String]
    /// nil: as wide as the row.
    let width: CGFloat?
    let minHeight: CGFloat
    let log: () -> Void
    let adjust: () -> Void

    /// Taps so far: each one restarts the ✓'s second.
    @State private var taps = 0
    @State private var confirmed = false
    /// The emoji's badge grows with the emoji, so large text doesn't cut it off.
    @ScaledMetric(relativeTo: .title3) private var badge: CGFloat = 32

    init(name: String, symbol: String, badges: [SavedMealBadges.Badge] = [], detail: [String], width: CGFloat?,
         minHeight: CGFloat, log: @escaping () -> Void, adjust: @escaping () -> Void) {
        self.name = name
        self.symbol = symbol
        self.badges = badges
        self.detail = detail
        self.width = width
        self.minHeight = minHeight
        self.log = log
        self.adjust = adjust
    }

    private var side: CGFloat { NinaBadge.side(32, scaled: badge) }

    var body: some View {
        Button {
            log()
            confirmed = true
            taps += 1
        } label: {
            face
        }
        .ninaPressable(.tile, plainOnMac: true)
        .accessibilityLabel("\(name), \(detail.first ?? "")")
        .accessibilityHint("Logs it. Touch and hold to adjust the amounts first.")
        .contextMenu {
            Button("Adjust & Log…", systemImage: "slider.horizontal.3", action: adjust)
            Button("Log", systemImage: "plus", action: log)
        }
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(for: RowAddSymbol.confirmation)
            guard !Task.isCancelled else { return }
            confirmed = false
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .top, spacing: NinaSpace.xs) {
                art
                Spacer(minLength: NinaSpace.xs)
                RowAddSymbol(confirmed: confirmed, scales: true)
            }
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            SavedMealDetailLine(detail: detail)
        }
        .padding(NinaSpace.m)
        .frame(width: width, alignment: .topLeading)
        .frame(maxWidth: width == nil ? .infinity : nil, minHeight: minHeight, alignment: .topLeading)
        .background(SavedMealTile.tileFill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .contentShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    @ViewBuilder
    private var art: some View {
        if badges.isEmpty {
            Text(symbol)
                .font(.system(size: side * NinaBadge.emojiRatio))
                .frame(width: side, height: side)
                .background(SavedMealTile.badgeFill, in: .rect(cornerRadius: NinaRadius.badge(side), style: .continuous))
                .accessibilityHidden(true)
        } else {
            SavedMealBadges(badges: Array(badges.prefix(3)), size: 28, ring: SavedMealTile.tileFill)
        }
    }

    // iPhone and iPad: a card on the sheet's grey. The Mac's sheet is white, so there the tile is
    // the inner grey with a white badge.
    #if os(macOS)
    static var tileFill: Color { NinaColor.inner }
    static var badgeFill: Color { NinaColor.card }
    #else
    static var tileFill: Color { NinaColor.card }
    static var badgeFill: Color { NinaColor.inner }
    #endif
}

/// A saved meal's detail on one line: the longest variant that fits, never cut mid-word (the
/// shortest is "456 kcal", which always fits a tile).
struct SavedMealDetailLine: View {
    let detail: [String]
    var font: Font = NinaFont.note
    /// A row at the largest sizes: when even the shortest doesn't fit, it wraps (a tile cuts it).
    var wraps = false

    /// Always three, longest first (a shorter list repeats its last one).
    private var options: [String] {
        let shown = detail.isEmpty ? [""] : detail
        return (0..<3).map { shown[min($0, shown.count - 1)] }
    }

    var body: some View {
        let options = self.options
        ViewThatFits(in: .horizontal) {
            whole(options[0])
            whole(options[1])
            whole(options[2])
            if wraps {
                Text(options[2])
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // Past the largest sizes (a strip turns into rows there): cut at the end as a last resort.
                Text(options[2])
                    .lineLimit(1)
            }
        }
        .font(font)
        .foregroundStyle(.secondary)
    }

    private func whole(_ text: String) -> some View {
        Text(text)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

/// A saved meal as a list row (round 9): with only one saved meal, and at the accessibility sizes,
/// where a strip of cards would be one lone card or cut its text. The same as a tile otherwise:
/// a tap logs it (⊕ → ✓), touch and hold for "Adjust & Log…". The detail is the longest variant
/// that fits whole on one line, as on a tile (never "319 kcal ·" over "3 foods"). At the
/// accessibility sizes the badges and ⊕ share the first line and the name gets the row's width.
struct SavedMealRow: View {
    let name: String
    let symbol: String
    let badges: [SavedMealBadges.Badge]
    /// Longest first (`SavedMealCardText.details`).
    let detail: [String]
    let log: () -> Void
    let adjust: () -> Void

    @State private var taps = 0
    @State private var confirmed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init(name: String, symbol: String, badges: [SavedMealBadges.Badge] = [], detail: [String],
         log: @escaping () -> Void, adjust: @escaping () -> Void) {
        self.name = name
        self.symbol = symbol
        self.badges = badges
        self.detail = detail
        self.log = log
        self.adjust = adjust
    }

    var body: some View {
        Button {
            log()
            confirmed = true
            taps += 1
        } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    // The badges and ⊕ on a line of their own, the name and detail under them at
                    // the row's full width (beside the scaled badges the name broke a syllable a line).
                    VStack(alignment: .leading, spacing: NinaSpace.xs) {
                        HStack(alignment: .center, spacing: NinaSpace.m) {
                            badgeView
                            Spacer(minLength: NinaSpace.s)
                            addSymbol
                        }
                        nameText
                        SavedMealDetailLine(detail: detail, font: NinaFont.rowDetail, wraps: true)
                    }
                } else {
                    HStack(spacing: NinaSpace.m) {
                        badgeView
                        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                            nameText
                            SavedMealDetailLine(detail: detail, font: NinaFont.rowDetail, wraps: false)
                        }
                        Spacer(minLength: NinaSpace.s)
                        addSymbol
                    }
                }
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(detail.first ?? "")")
        .accessibilityHint("Logs it. Touch and hold to adjust the amounts first.")
        .contextMenu {
            Button("Adjust & Log…", systemImage: "slider.horizontal.3", action: adjust)
            Button("Log", systemImage: "plus", action: log)
        }
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(for: RowAddSymbol.confirmation)
            guard !Task.isCancelled else { return }
            confirmed = false
        }
    }

    /// The meal's symbol, or up to three of its foods' badges.
    @ViewBuilder
    private var badgeView: some View {
        if badges.isEmpty {
            SymbolBadge(symbol, size: NinaBadge.row)
        } else {
            SavedMealBadges(badges: Array(badges.prefix(3)), size: 30)
        }
    }

    private var nameText: some View {
        Text(name)
            .font(NinaFont.row)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var addSymbol: some View {
        RowAddSymbol(confirmed: confirmed, scales: true)
            .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
    }
}

// MARK: Where it goes

/// The log sheet's device-only choices (`@AppStorage`, never synced).
enum LogSheetStorage {
    /// The meal menu's "Close After Adding".
    static let closesAfterAdd = "nina.log.closesAfterAdd"
    /// Round 9: × on "Set up Ask Nina in Settings → AI, …" (`LogAISetupRow`).
    static let aiSetupHidden = "nina.log.aiSetupHidden"
}

/// "To 🍝 Dinner · Today ⌄": the meal (and day) food goes to, as a menu – the meals first, then
/// what the caller adds (the log sheet: the day and "Close After Adding"). Used by the log sheet's
/// context bar and Adjust & Log's first row.
struct MealTargetMenu<Extra: View>: View {
    @Binding var meal: String
    let meals: [MealSlot]
    /// "To", "For" (a day ahead).
    let word: String
    /// "Today", "Yesterday", "Mon 3 Mar"; nil leaves the day out (no room, or no day to show).
    let dayText: String?
    /// The whole line as VoiceOver reads it: "Log to Dinner, today".
    let spoken: String
    let hint: String
    let extra: Extra

    @Environment(\.dynamicTypeSize) private var typeSize

    init(meal: Binding<String>, meals: [MealSlot], word: String, dayText: String?, spoken: String,
         hint: String = "Choose the meal to log to", @ViewBuilder extra: () -> Extra) {
        _meal = meal
        self.meals = meals
        self.word = word
        self.dayText = dayText
        self.spoken = spoken
        self.hint = hint
        self.extra = extra()
    }

    private var slot: MealSlot {
        meals.first { $0.id == meal }
            ?? MealSlot(id: meal, name: meal.hasPrefix("meal-") ? "Other meal" : meal.capitalized, emoji: "🍽️", minutes: 12 * 60)
    }

    var body: some View {
        Menu {
            Section("Meal") {
                Picker("Meal", selection: $meal) {
                    ForEach(meals) { (option: MealSlot) in
                        Text("\(option.emoji) \(option.name)").tag(option.id)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            extra
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(spoken)
        .accessibilityHint(hint)
    }

    /// One line; the day keeps its room and the meal's name gives way first. At the accessibility
    /// sizes one line only where it fits whole (Adjust & Log), else the day goes on a line of its
    /// own (the log sheet, beside Scan and Quick Calories), so it is never cut.
    private var label: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    oneLine
                        .fixedSize(horizontal: true, vertical: false)
                    twoLines
                }
            } else {
                oneLine
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.vertical, NinaSpace.xs)
        .contentShape(.rect)
    }

    /// "To 🍝 Dinner · Today ⌄".
    private var oneLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
            mealText
            if let dayText {
                Text("\u{00B7} \(dayText)")
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
            }
            chevron
        }
        .lineLimit(1)
    }

    /// "To 🍝 Dinner ⌄" over "Today".
    private var twoLines: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                mealText
                    .lineLimit(2)
                chevron
            }
            if let dayText {
                Text(dayText)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var mealText: some View {
        Text("\(word) \(slot.emoji) \(slot.name)")
            .foregroundStyle(NinaColor.accent)
    }

    private var chevron: some View {
        Image(systemName: "chevron.down")
            .font(.footnote.weight(.bold))
            .imageScale(.small)
            .foregroundStyle(NinaColor.accent)
            .accessibilityHidden(true)
    }
}

extension MealTargetMenu where Extra == EmptyView {
    init(meal: Binding<String>, meals: [MealSlot], word: String, dayText: String?, spoken: String,
         hint: String = "Choose the meal to log to") {
        self.init(meal: meal, meals: meals, word: word, dayText: dayText, spoken: spoken, hint: hint) { EmptyView() }
    }
}

/// The log sheet's day choices inside its meal menu: Yesterday, Today and Tomorrow (the current
/// one ticked; another day it is on joins them, ticked), then "Other Day…", which opens the
/// calendar (`LogDayPickerSheet`).
struct LogDayMenuSection: View {
    let day: DayKey
    let today: DayKey
    let choose: (DayKey) -> Void
    let other: () -> Void

    private var days: [DayKey] {
        let near = LogDayChoice.allCases.compactMap { $0.day(today: today) }
        return near.contains(day) ? near : near + [day]
    }

    var body: some View {
        Section("Day") {
            Picker("Day", selection: Binding(get: { day }, set: { choose($0) })) {
                ForEach(days, id: \.self) { (option: DayKey) in
                    Text(Fmt.dayTitle(option, today: today)).tag(option)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Button(LogDayChoice.other.title, systemImage: "calendar", action: other)
        }
    }
}

/// A day for the log sheet from a calendar (its "Other Day…"): a tap on a day picks it and closes.
struct LogDayPickerSheet: View {
    @Binding var day: DayKey
    let today: DayKey

    @Environment(\.dismiss) private var dismiss

    private var date: Binding<Date> {
        Binding {
            day.date()
        } set: { picked in
            let key = DayKey(date: picked)
            guard key != day else { return }
            day = key
            dismiss()
        }
    }

    /// Five years back to a year ahead.
    private var range: ClosedRange<Date> {
        today.adding(days: -5 * 366).date()...today.adding(days: 366).date()
    }

    var body: some View {
        NavigationStack {
            // Scrolls at large text sizes rather than cutting the calendar off.
            ScrollView {
                DatePicker("Day", selection: date, in: range, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(NinaColor.accent)
                    .padding(.horizontal, NinaSpace.l)
            }
            .navigationTitle("Log to Another Day")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Today") {
                        day = today
                        dismiss()
                    }
                    .disabled(day == today)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .sheetFrame(minWidth: 360, minHeight: 420)
    }
}

/// A round icon button in the log sheet's context bar (Scan, Quick Calories): the accent symbol,
/// a full 44-point target, its name for VoiceOver and as the Mac's tooltip.
struct LogToolButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    init(_ title: String, symbol: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(NinaColor.accent)
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .help(title)
    }
}
