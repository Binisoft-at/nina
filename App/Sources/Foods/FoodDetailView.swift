import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore

/// Everything about a food (round 6): the badge and name on top, a serving picked with chips, its
/// energy with where it comes from (protein / carbs / fat), the nutrition table (one row per
/// nutrient at large text), highlights explained, how often you eat it, tags and where the values
/// come from. "Log This Food" sits in the action bar; ★ and ••• (customize, hide, delete) in the
/// toolbar on iPhone and iPad, as rows on the Mac.
struct FoodDetailView: View {
    let record: FoodRecord
    let mode: FoodPickMode
    var showsDone = false

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var meal = ""
    @State private var portion: AmountText?
    /// The amount page: after Add it goes back here (or the sheet closes), so a second tap can't
    /// log the food twice.
    @State private var showsPortion = false
    @State private var tagText = ""
    @State private var editingTags = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The live version (favourite and tags change while the page is open).
    private var current: FoodRecord { app.library.record(record.ref) ?? record }

    var body: some View {
        let food = current
        Form {
            heroSection(food)
            servingSection(food)
            Section {
                NutritionLabel(record: food, amount: portion)
            } header: {
                Text("Nutrition facts")
            }
            .ninaRowSurface()
            highlightsSection(food)
            historySection(food)
            tagsSection(food)
            #if os(macOS)
            actionsSection(food)
            #endif
            Section {
                Text(sourceText(food))
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle(food.displayName(app.language))
        .inlineNavigationTitle()
        #if !os(macOS)
        .toolbar { toolbar(food) }
        #endif
        .sheetActionBar(primary: logAction, cancel: macDone)
        .navigationDestination(isPresented: $showsPortion) {
            PortionView(record: current, mode: .log(day: app.selectedDay, meal: meal), day: app.selectedDay, meal: $meal) { _ in
                if showsDone {
                    dismiss()
                } else {
                    showsPortion = false
                }
            }
        }
        .onAppear {
            if meal.isEmpty { meal = app.suggestedMeal().id }
            if portion == nil { portion = portionOptions.first }
        }
    }

    // MARK: Sections

    /// Badge, name, the other language's name, brand and category – in the content, not a card.
    private func heroSection(_ food: FoodRecord) -> some View {
        Section {
            SheetHero(food.displayName(app.language), subtitle: heroSubtitle(food)) {
                CategoryBadge(category: food.category, emoji: food.emoji, size: 64)
                    .accessibilityHidden(true)
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    private func heroSubtitle(_ food: FoodRecord) -> String {
        var parts: [String] = []
        if let other = food.secondaryName(app.language) { parts.append(other) }
        if !food.brand.isEmpty { parts.append(food.brand) }
        parts.append(food.category.title)
        return parts.joined(separator: " · ")
    }

    /// The serving as chips ("per 100 g · 1 medium (118 g)"), its energy in big numbers, where the
    /// energy comes from, and the highlights. At the accessibility text sizes the energy comes
    /// first: the chips wrap to one a line there, and below them "105 kcal" sat half under
    /// "Log This Food" when the page opened.
    private func servingSection(_ food: FoodRecord) -> some View {
        Section {
            if typeSize.isAccessibilitySize {
                energyRow(food)
                servingChips(food)
            } else {
                servingChips(food)
                energyRow(food)
            }
        } header: {
            Text("Energy")
        }
        .ninaRowSurface()
    }

    /// One chip per serving; the chosen one is filled.
    private func servingChips(_ food: FoodRecord) -> some View {
        NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.s) {
            FilterChip(per100Title(food), isOn: portion == nil) { portion = nil }
            ForEach(portionOptions, id: \.unitLabel) { (option: AmountText) in
                FilterChip(Fmt.amount(option), isOn: portion?.unitLabel == option.unitLabel) { portion = option }
            }
        }
        .padding(.vertical, NinaSpace.xs)
        // The row's line starts at the card's edge, under the first chip (it followed that
        // chip's text and looked indented).
        .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
    }

    /// "105 kcal", where the energy comes from, and the highlights.
    private func energyRow(_ food: FoodRecord) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            energyLine(food)
            EnergySplitBar(values: food.nutrients)
            if !food.highlights.isEmpty {
                HighlightBadges(highlights: food.highlights)
            }
        }
        .padding(.vertical, NinaSpace.xs)
    }

    /// "105 kcal" for the chosen serving, with what it is for.
    private func energyLine(_ food: FoodRecord) -> some View {
        let kcal = portion.map { food.nutrients(forAmount: $0.total).energy } ?? food.nutrients.energy
        let label = portion.map { "in \(Fmt.amount($0))" } ?? per100Title(food)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                MetricText(value: Fmt.energy(kcal, showUnit: false), unit: "kcal", font: NinaFont.metricL, numericValue: kcal)
                Spacer(minLength: NinaSpace.s)
                Text(label)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                MetricText(value: Fmt.energy(kcal, showUnit: false), unit: "kcal", font: NinaFont.metricL, numericValue: kcal)
                Text(label)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func per100Title(_ food: FoodRecord) -> String {
        food.unit == .serving ? "per serving" : "per 100 \(food.unit.symbol)"
    }

    @ViewBuilder
    private func highlightsSection(_ food: FoodRecord) -> some View {
        if !food.highlights.isEmpty {
            Section("Why these badges") {
                ForEach(food.highlights, id: \.self) { highlight in
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        Text(highlight.title).font(.subheadline.weight(.semibold))
                        Text(highlight.explanation).font(NinaFont.note).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .ninaRowSurface()
        }
    }

    @ViewBuilder
    private func historySection(_ food: FoodRecord) -> some View {
        if let usage = app.library.usage(of: food.ref) {
            Section("Your history") {
                LabeledContent("Logged", value: "\(usage.count)× in the last 6 months")
                if let last = usage.lastUsed {
                    LabeledContent("Last time", value: last.formatted(.relative(presentation: .named)))
                }
                if usage.lastAmount > 0, food.unit != .serving {
                    LabeledContent("Usually", value: "\(Fmt.number(usage.lastAmount.rounded())) \(food.unit.symbol)")
                }
            }
            .ninaRowSurface()
        }
    }

    private func tagsSection(_ food: FoodRecord) -> some View {
        Section {
            if food.tags.isEmpty, !editingTags {
                Button("Add Tags", systemImage: "number") { startEditingTags(food) }
            } else if editingTags {
                TextField("breakfast, high-protein, quick", text: $tagText)
                    .onSubmit { saveTags() }
                Button("Save Tags") { saveTags() }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    NinaFlow(spacing: NinaSpace.xs + 2, lineSpacing: NinaSpace.xs + 2) {
                        ForEach(food.tags, id: \.self) { (tag: String) in
                            Chip(text: "#" + tag, tint: NinaColor.accent, ink: NinaColor.accentInk)
                        }
                    }
                    Spacer(minLength: 0)
                    Button("Edit") { startEditingTags(food) }
                        .ninaLink()
                }
            }
        } header: {
            Text("Tags")
        } footer: {
            Text("Group and filter foods by your own labels in the Foods tab.")
        }
        .ninaRowSurface()
    }

    /// The Mac: favorites, customize, hide and delete as rows (iPhone and iPad: ★ and ••• in the
    /// toolbar).
    private func actionsSection(_ food: FoodRecord) -> some View {
        Section {
            Button(food.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: food.isFavorite ? "star.slash" : "star") {
                app.toggleFavorite(food)
            }
            foodActions(food)
        }
    }

    /// Customize or edit, save as a new food, hide from search, delete (an own food).
    @ViewBuilder
    private func foodActions(_ food: FoodRecord) -> some View {
        if food.ref.kind != .recipe {
            Button(food.recordID == nil ? "Customize (Your Own Values or Portions)" : "Edit Food", systemImage: "pencil") {
                FoodActions.edit(food, app: app)
            }
            Button("Save as New Food…", systemImage: "plus.square.on.square") {
                var draft = FoodDraft(name: food.name + " (copy)", nameDE: food.nameDE, brand: food.brand, category: food.category,
                                      tags: food.tags, unit: food.unit == .milliliter ? .milliliter : .gram, nutrients: food.nutrients,
                                      servings: food.servings)
                draft.isFavorite = false
                app.present(.newFood(draft))
            }
        }
        if food.ref.kind == .catalog {
            Button("Hide from Search", systemImage: "eye.slash") {
                FoodActions.hide(food, app: app)
                dismiss()
            }
        }
        if let id = food.recordID, food.ref.kind == .food, let own = app.store.food(id) {
            Button("Delete Food", systemImage: "trash", role: .destructive) {
                app.trash(own)
                dismiss()
            }
        }
    }

    // MARK: Toolbar and action bar

    #if !os(macOS)
    @ToolbarContentBuilder
    private func toolbar(_ food: FoodRecord) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            favoriteButton(food)
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                foodActions(food)
            } label: {
                Label("More", systemImage: "ellipsis")
            }
        }
        if showsDone {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .ninaConfirmTint()
            }
        }
    }
    #endif

    /// ★ – VoiceOver hears whether the food is a favorite ("Favorite, selected").
    private func favoriteButton(_ food: FoodRecord) -> some View {
        let isOn = food.isFavorite
        return Button {
            app.toggleFavorite(food)
        } label: {
            Image(systemName: isOn ? "star.fill" : "star")
                .foregroundStyle(NinaColor.favorite)
        }
        .accessibilityLabel("Favorite")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(isOn ? "Removes it from your favorites" : "Adds it to your favorites")
    }

    /// "Log This Food" (only when logging).
    private var logAction: SheetAction? {
        guard mode.isLogging else { return nil }
        return SheetAction("Log This Food", symbol: "plus") { showsPortion = true }
    }

    /// The Mac sheet's footer has Done (Esc) where iPhone has it in the toolbar.
    private var macDone: SheetAction? {
        #if os(macOS)
        guard showsDone else { return nil }
        return SheetAction("Done") { dismiss() }
        #else
        return nil
        #endif
    }

    // MARK: Data

    private var portionOptions: [AmountText] {
        let food = current
        var options = food.servings.map {
            AmountText(quantity: 1, unitLabel: $0.label(app.language), unitAmount: $0.amount, baseUnit: food.unit)
        }
        if food.usualAmount > 0, !food.servings.contains(where: { abs($0.amount - food.usualAmount) < 0.5 }), food.unit != .serving {
            options.insert(AmountText(quantity: food.usualAmount.rounded(), unitLabel: food.unit.symbol, unitAmount: 1, baseUnit: food.unit), at: 0)
        }
        var seen = Set<String>()
        return options.filter { seen.insert($0.unitLabel).inserted }
    }

    private func startEditingTags(_ food: FoodRecord) {
        tagText = food.tags.joined(separator: ", ")
        editingTags = true
    }

    private func saveTags() {
        let tags = tagText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        app.store.setTags(current, tags)
        editingTags = false
    }

    private func sourceText(_ food: FoodRecord) -> String {
        switch food.source {
        case .catalog:
            if food.ref.rawValue.hasPrefix("usda:") {
                return "Values: USDA National Nutrient Database for Standard Reference (SR28), public domain. ID \(food.ref.rawValue.dropFirst(5))."
            }
            return "Values: typical values for this kind of product (labels or a recipe calculation from USDA ingredients). Customize it to use your product's label."
        case .barcode: return "Your food, from Open Food Facts (ODbL) – values entered by the community."
        case .imported: return "Your food, imported from a CSV file."
        case .recipe: return "Your recipe; values are the sum of its ingredients."
        case .custom: return "Your own food."
        case .ai: return "Made by Nina from your words – the values are an estimate. Check them against the label."
        }
    }
}

/// Where a food's energy comes from: one capsule split into protein, carbs and fat (their share of
/// the kcal), with the percentages under it. Nothing when it has no macros (water, coffee).
struct EnergySplitBar: View {
    let values: NutrientValues

    private struct Part: Identifiable {
        let nutrient: Nutrient
        let share: Double
        var id: String { nutrient.rawValue }
    }

    private var parts: [Part] {
        let shares = values.macroShares
        return [Part(nutrient: .protein, share: shares.protein), Part(nutrient: .carbs, share: shares.carbs),
                Part(nutrient: .fat, share: shares.fat)]
    }

    var body: some View {
        let shown = parts.filter { $0.share > 0.001 }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                bar(shown)
                NinaFlow(spacing: NinaSpace.m, lineSpacing: NinaSpace.xs) {
                    ForEach(parts) { (part: Part) in
                        legend(part)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
    }

    private func bar(_ shown: [Part]) -> some View {
        GeometryReader { (proxy: GeometryProxy) in
            let gaps = CGFloat(max(shown.count - 1, 0)) * 2
            let width = max(proxy.size.width - gaps, 0)
            HStack(spacing: 2) {
                ForEach(shown) { (part: Part) in
                    Rectangle()
                        .fill(NutrientStyle.color(part.nutrient))
                        .frame(width: width * part.share)
                }
            }
        }
        .frame(height: 10)
        .clipShape(Capsule())
    }

    private func legend(_ part: Part) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(NutrientStyle.color(part.nutrient))
                .frame(width: 8, height: 8)
            Text(part.nutrient.shortTitle)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            Text(Fmt.percent(part.share))
                .font(NinaFont.metricXS)
                .foregroundStyle(NutrientStyle.ink(part.nutrient))
        }
    }

    private var spoken: String {
        let text = parts.map { "\($0.nutrient.shortTitle) \(Fmt.percent($0.share))" }.joined(separator: ", ")
        return "Energy from \(text)"
    }
}
