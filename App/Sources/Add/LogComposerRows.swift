import SwiftUI
import NinaCore

// Round 9 – the log sheet's list rows around the field (`LogComposer`): what is up next for the
// meal, the row that hands the text to Nina, "No food called …" as a row, and the quiet hint to set
// up Ask Nina. iPhone, iPad and Mac (the Mac keeps its field at the top, the rows are the same).

/// "Up next" while the field is empty: the food planned for the meal (✓ Eaten marks it eaten) and
/// the meal's usual food (a tap logs it).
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

/// A planned food: its badge, name and "Planned · 1 serving · 245 kcal", and "✓ Eaten".
private struct LogPlannedRow: View {
    let entry: LogEntry
    let eaten: () -> Void

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            CategoryBadge(category: entry.foodCategory, emoji: entry.foodEmoji, size: 36)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(entry.displayName)
                    .font(NinaFont.row)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Planned \u{00B7} \(Fmt.amount(entry.amount)) \u{00B7} \(Fmt.energy(entry.energy))")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: NinaSpace.s)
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
                .background(NinaColor.accent.opacity(0.14), in: .capsule)
                .frame(minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel("Mark \(entry.displayName) as eaten")
        }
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
            HStack(spacing: NinaSpace.m) {
                CategoryBadge(category: suggestion.category, emoji: suggestion.emoji, size: 36)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(suggestion.title)
                        .font(NinaFont.row)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(suggestion.detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: NinaSpace.s)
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
    let send: () -> Void

    var body: some View {
        Button(action: send) {
            HStack(spacing: NinaSpace.m) {
                Image(systemName: "sparkles")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(NinaColor.accentInk)
                    .frame(width: 36, height: 36)
                    .ninaTinted(NinaColor.accent, in: .rect(cornerRadius: NinaRadius.badge(36), style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text("Nina logs \u{201C}\(text)\u{201D}")
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("New foods get estimated values, and Nina tells you what it added.")
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: NinaSpace.s)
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
        .accessibilityHint("New foods get estimated values")
    }
}

/// "No food called …" as a row (round 9: the loose hits under "Other foods" stay visible below):
/// create it from the label, scan its barcode, or log just the calories.
struct LogNotFoundRow: View {
    let name: String
    /// False when picking an ingredient: only Create.
    let isLogging: Bool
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
            NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.s) {
                Button(action: create) {
                    Label("Create \u{201C}\(name)\u{201D}", systemImage: "square.and.pencil")
                        .lineLimit(1)
                }
                .buttonStyle(.borderedProminent)
                .tint(NinaColor.actionFill)
                if isLogging {
                    Button(scanTitle, systemImage: scanSymbol, action: scan)
                        .buttonStyle(.bordered)
                    Button("Quick Calories", systemImage: "bolt.fill", action: quickCalories)
                        .buttonStyle(.bordered)
                }
            }
            .padding(.top, NinaSpace.xxs)
        }
        .padding(.vertical, NinaSpace.xs)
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
