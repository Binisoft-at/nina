import SwiftUI
import NinaCore

// Round 9 – the log sheet's list rows around the field (`LogComposer`): what is up next for the
// meal, the row that hands the text to Nina, "No food called …" as a row, and the quiet hint to set
// up Ask Nina. iPhone, iPad and Mac (the Mac keeps its field at the top, the rows are the same).

/// "Up next" while the field is empty: the food planned for the meal (its dashed circle, or "✓ Eaten"
/// at the accessibility sizes, marks it eaten) and the meal's usual food (a tap logs it).
struct LogUpNextSection: View {
    let planned: [LogEntry]
    let suggestions: [TodayMealSuggestion]
    let eaten: ([LogEntry]) -> Void
    let log: (TodayMealSuggestion) -> Void

    var body: some View {
        Section {
            ForEach(planned) { (entry: LogEntry) in
                LogPlannedRow(entry: entry) { eaten([entry]) }
            }
            .ninaRowSurface()
            ForEach(suggestions) { (suggestion: TodayMealSuggestion) in
                LogSuggestionRow(suggestion: suggestion) { log(suggestion) }
            }
            .ninaRowSurface()
        } header: {
            Text("Up next")
        }
    }
}

/// A planned food, laid out like the food rows below it (`NinaFoodRow`): its badge, "name … 317
/// kcal" with "Planned · 1 fillet (154 g)" under it, and the dashed circle of Today's planned
/// entries in the 44 pt column where the other rows have ⊕ – a tap turns it into ✓, then marks the
/// food eaten. Every kcal of the sheet ends at one edge, and the name keeps the width of a food
/// row's (a "✓ Eaten" capsule there broke "Potatoes, boiled" onto two lines). At the accessibility
/// sizes the badge sits at the top and the kcal and "✓ Eaten" move under the name (as
/// `QuickMatchRow` does), so the name keeps the row's width instead of breaking beside the button.
private struct LogPlannedRow: View {
    let entry: LogEntry
    let eaten: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The circle shows ✓ for a moment before the food is marked eaten.
    @State private var ticked = false

    var body: some View {
        if typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: NinaSpace.m) {
                badge
                    // The line starts with the name, as in NinaFoodRow, not inside the badge.
                    .alignmentGuide(.listRowSeparatorLeading) { (dimensions: ViewDimensions) -> CGFloat in
                        dimensions[HorizontalAlignment.trailing] + NinaSpace.m
                    }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    Text(entry.displayName)
                        .font(NinaFont.row)
                        .fixedSize(horizontal: false, vertical: true)
                    MetricText(value: energy, unit: "kcal", font: NinaFont.metricS)
                        .lineLimit(1)
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    eatenButton
                }
                Spacer(minLength: 0)
            }
        } else {
            HStack(spacing: NinaSpace.s) {
                NinaFoodRow(entry.displayName, detail: detail, value: energy) { badge }
                markButton
            }
            .onChange(of: entry.isPlanned) { ticked = false }
        }
    }

    private var badge: some View {
        CategoryBadge(category: entry.foodCategory, emoji: entry.foodEmoji, size: 36)
    }

    /// "Planned · 1 fillet (154 g)" (the kcal stand on the name's line, as in the food rows).
    private var detail: String {
        "Planned \u{00B7} \(Fmt.amount(entry.amount))"
    }

    private var energy: String {
        Fmt.energy(entry.energy, showUnit: false)
    }

    /// The dashed circle (as on Today's planned entries): 26 pt in a 44 pt target, ✓ where the
    /// finger is, then the food is marked eaten a moment later.
    private var markButton: some View {
        Button {
            guard !ticked else { return }
            ticked = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                eaten()
            }
        } label: {
            Image(systemName: ticked ? "checkmark.circle.fill" : "circle.dashed")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(NinaColor.accent)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Mark \(entry.displayName) as eaten")
    }

    /// "✓ Eaten" under the name at the accessibility sizes.
    private var eatenButton: some View {
        Button(action: eaten) {
            HStack(spacing: NinaSpace.xs) {
                Image(systemName: "checkmark")
                Text("Eaten")
            }
            .font(NinaFont.label)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(NinaColor.accentInk)
            .padding(.horizontal, NinaSpace.m)
            .padding(.vertical, NinaSpace.xs + 2)
            .ninaTinted(NinaColor.accent, in: Capsule())
            .frame(minHeight: NinaSpace.hitTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Mark \(entry.displayName) as eaten")
    }
}

/// The meal's usual food or saved meal: a tap logs it (⊕ → ✓ for a second).
private struct LogSuggestionRow: View {
    let suggestion: TodayMealSuggestion
    let log: () -> Void

    @State private var taps = 0
    @State private var confirmed = false

    var body: some View {
        Button {
            log()
            confirmed = true
            taps += 1
        } label: {
            // Like a food row (FoodRow): "name … 119 kcal", the amount under it, then ⊕. At the
            // accessibility sizes the kcal moves under the name (`NinaFoodRow`).
            HStack(spacing: NinaSpace.s) {
                NinaFoodRow(suggestion.title, detail: suggestion.amountDetail,
                            value: Fmt.energy(suggestion.energy, showUnit: false)) {
                    CategoryBadge(category: suggestion.category, emoji: suggestion.emoji, size: 36)
                }
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                RowAddSymbol(confirmed: confirmed, scales: true)
                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(suggestion.title), \(suggestion.detail)")
        .accessibilityHint("Logs it")
        .task(id: taps) {
            guard taps > 0 else { return }
            try? await Task.sleep(for: RowAddSymbol.confirmation)
            guard !Task.isCancelled else { return }
            confirmed = false
        }
    }
}

/// Nothing close enough was found and Nina is ready: "✦ Nina logs “Zwetschkenfleck vom Bäcker”"
/// – new foods get estimated values. A tap sends the text to Nina (as Return does).
struct LogNinaRow: View {
    /// The food words ("Zwetschkenfleck vom Bäcker").
    let text: String
    /// Settings → AI → "Review before adding" (round 10, on by default): Nina's suggestion is
    /// shown before anything is added; off, it goes in at once, with Undo.
    let reviewsFirst: Bool
    let send: () -> Void
    /// The ✦ tile is as big as the food badges in the rows below ("Other foods"), so the titles line up.
    @ScaledMetric(relativeTo: .body) private var scaledBadge: CGFloat = NinaBadge.row

    private var badgeSide: CGFloat { NinaBadge.side(NinaBadge.row, scaled: scaledBadge) }

    var body: some View {
        Button(action: send) {
            HStack(spacing: NinaSpace.m) {
                Image(systemName: "sparkles")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(NinaColor.accentInk)
                    .frame(width: badgeSide, height: badgeSide)
                    .ninaTinted(NinaColor.accent, in: .rect(cornerRadius: NinaRadius.badge(badgeSide), style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text("Nina logs \u{201C}\(text)\u{201D}")
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // All the width between the tile and the arrow: beside a Spacer the texts were
                // offered only part of it and wrapped into short lines.
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, NinaColor.actionFill)
                    .font(.title2)
                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Let Nina log \u{201C}\(text)\u{201D}")
        .accessibilityHint(detail)
    }

    /// What happens to Nina's answer (Today's field says the same).
    private var detail: String {
        reviewsFirst
            ? "New foods get estimated values, and you see it all before it\u{2019}s added."
            : "New foods get estimated values, and Nina adds it all at once, with Undo."
    }
}

/// "No food called …" as a row (round 9: the loose hits under "Other foods" stay visible below):
/// create it from the label, scan its barcode, or log just the calories.
struct LogNotFoundRow: View {
    let name: String
    /// False when picking an ingredient: only Create.
    let isLogging: Bool
    /// False under the composer while it shows Create ↵, the barcode and ⚡ right below: the
    /// buttons twice in one screen looked like a doubled layout. The words stay.
    let showsActions: Bool
    let scanTitle: String
    let scanSymbol: String
    let create: () -> Void
    let scan: () -> Void
    let quickCalories: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Label {
                Text("No food called \u{201C}\(name)\u{201D}")
                    .font(NinaFont.row.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
            }
            Text(isLogging ? "Create it from the label, scan its barcode, or log just the calories."
                           : "Create it from the label.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if showsActions {
                actions
            }
        }
        .padding(.vertical, NinaSpace.xs)
    }

    /// Create, Scan a Barcode and Quick Calories.
    private var actions: some View {
        // The titles are an HStack of symbol and text, never a Label: in an iPhone list row
        // NinaFlow measured the Labels without their titles (a blank pill, narrow tall capsules).
        NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.s) {
            // A long name shortens ("Create “Zwetschken…”") instead of running past the row.
            Button(action: create) {
                actionTitle("Create \u{201C}\(name)\u{201D}", symbol: "square.and.pencil")
            }
            .buttonStyle(.borderedProminent)
            .tint(NinaColor.actionFill)
            if isLogging {
                Button(action: scan) {
                    actionTitle(scanTitle, symbol: scanSymbol)
                        .fixedSize()
                }
                .buttonStyle(.bordered)
                Button(action: quickCalories) {
                    actionTitle("Quick Calories", symbol: "bolt.fill")
                        .fixedSize()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.top, NinaSpace.xxs)
    }

    /// A button's symbol and title on one line (VoiceOver reads the title).
    private func actionTitle(_ title: String, symbol: String) -> some View {
        HStack(spacing: NinaSpace.xs) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            Text(title)
        }
        .lineLimit(1)
    }
}

/// Ask Nina is on but can't log yet (no key, no consent, no model): one quiet row to set it up,
/// with × to hide it on this device (`LogSheetStorage.aiSetupHidden`).
struct LogAISetupRow: View {
    let open: () -> Void
    let hide: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.s) {
            Button(action: open) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(NinaColor.accentInk)
                        .accessibilityHidden(true)
                    Text("Set up Ask Nina in Settings \u{2192} AI, and Nina adds foods it doesn\u{2019}t know.")
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens Settings \u{2192} AI")
            Button(action: hide) {
                Image(systemName: "xmark")
                    .font(NinaFont.note.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide")
        }
    }
}
