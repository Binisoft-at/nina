import SwiftUI
import BinisoftKit
import NinaCore

/// Round 10, the food camera's "No AI needed" card (NinaCore `PhotoFoodCard`): a product's barcode
/// looked up – your own food with it first, else Open Food Facts – or a nutrition table read from
/// the photo on the device. Nothing goes to Nina.
///
/// - Top: "No AI needed – here's the data" (or "– read from the label"), the product's name and
///   brand (a label: a name field), the Nutri-Score letter when Open Food Facts has one – plain
///   information with an ⓘ, never a verdict on the food.
/// - The values per 100 g (100 ml) and per serving: kcal, protein, carbs, fat, sugar and salt.
/// - The amount (a serving when there is one, else 100 g) and one tap per meal: the target meal
///   first and prominent ("Add to Lunch · 95 kcal"), the others in one row over it (or one menu).
///   Adding saves a product or a label as your own food (next time its barcode is known at once –
///   a label keeps the barcode nobody knew, also one from before its photo: `keepsBarcodeLine`)
///   and logs it – the toast and Today's ⋯ undo both.
/// - "Not right? Take a photo instead" (back to the camera, this code ignored), "Ask Nina instead"
///   (the same photo to Nina, when there is one) and where the values are from.
struct FoodCodeCard: View {
    let card: PhotoFoodCard
    let day: DayKey
    let meal: String
    /// Why the camera came here ("Open Food Facts doesn't know this barcode – here's what the label says.").
    let note: String?
    /// "Not right? Take a photo instead" (nil: not offered).
    let photoInsteadTitle: String?
    let offersNina: Bool
    let onPhotoInstead: () -> Void
    let onAskNina: () -> Void
    let onLogged: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var name = ""
    @State private var amount: AmountText
    @State private var isAdding = false
    @State private var logged = 0

    init(card: PhotoFoodCard, day: DayKey, meal: String, language: FoodLanguage, note: String? = nil,
         photoInsteadTitle: String? = PhotoLogFlow.takePhotoInstead, offersNina: Bool = false,
         onPhotoInstead: @escaping () -> Void = {}, onAskNina: @escaping () -> Void = {}, onLogged: @escaping () -> Void) {
        self.card = card
        self.day = day
        self.meal = meal
        self.note = note
        self.photoInsteadTitle = photoInsteadTitle
        self.offersNina = offersNina
        self.onPhotoInstead = onPhotoInstead
        self.onAskNina = onAskNina
        self.onLogged = onLogged
        _amount = State(initialValue: card.defaultAmount(language: language))
    }

    private var record: FoodRecord { card.record(name: name) }
    private var values: NutrientValues { card.values(for: amount) }

    var body: some View {
        Form {
            headerSection
            tableSection
            amountSection
            otherWaysSection
        }
        .formStyle(.grouped)
        .ninaListSurface()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) { mealBar }
        #else
        .safeAreaInset(edge: .bottom, spacing: 0) { mealBar }
        #endif
        .sensoryFeedback(NinaHaptic.success, trigger: logged)
    }

    // MARK: Header

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                // The symbol inline: a wrapped line starts at the card's edge like the name under
                // it (a Label's icon column pushed only the first line in).
                Text("\(Image(systemName: card.isLabel ? "text.viewfinder" : "barcode.viewfinder")) \(card.headline)")
                    .font(NinaFont.label)
                    .foregroundStyle(NinaColor.accentInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(card.headline)
                if card.isLabel {
                    TextField("Name, for example Crackers", text: $name)
                        .font(NinaFont.cardTitle)
                        .textFieldStyle(.plain)
                        .submitLabel(.done)
                        .accessibilityLabel("Name of the food")
                } else {
                    Text(card.name(typed: "", language: app.language))
                        .font(NinaFont.cardTitle)
                        .fixedSize(horizontal: false, vertical: true)
                    if !card.draft.brand.isEmpty {
                        Text(card.draft.brand)
                            .font(NinaFont.rowDetail)
                            .foregroundStyle(.secondary)
                    }
                }
                if let score = card.nutriScore {
                    NutriScoreBadge(score: score)
                }
                if let note {
                    Text(note)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let keeps = card.keepsBarcodeLine {
                    Label(keeps, systemImage: "barcode")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(card.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.circle")
                        .font(NinaFont.note)
                        .foregroundStyle(NinaColor.outsideInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, NinaSpace.xs)
        }
        .ninaRowSurface()
    }

    // MARK: The values

    private var tableSection: some View {
        Section {
            if typeSize.isAccessibilitySize {
                ForEach(card.rows) { row in
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        Text(row.title).font(NinaFont.row)
                        Text("\(text(row.per100, row)) \(card.per100Title.lowercased())")
                            .font(NinaFont.rowDetail)
                        if let perServing = row.perServing, let title = card.servingTitle(language: app.language) {
                            Text("\(text(perServing, row)) \(title.lowercased())")
                                .font(NinaFont.rowDetail)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                table
            }
        } header: {
            Text("Nutrition")
        } footer: {
            Text(card.sourceLine)
        }
        .ninaRowSurface()
    }

    private var table: some View {
        let servingTitle = card.servingTitle(language: app.language)
        return Grid(alignment: .leading, horizontalSpacing: NinaSpace.m, verticalSpacing: NinaSpace.s) {
            GridRow {
                Color.clear.frame(width: 1, height: 1)
                Text(card.per100Title)
                    .gridColumnAlignment(.trailing)
                if let servingTitle {
                    Text(servingTitle)
                        .gridColumnAlignment(.trailing)
                        .multilineTextAlignment(.trailing)
                }
            }
            .font(NinaFont.label)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
            ForEach(card.rows) { row in
                GridRow {
                    // The names' column takes the slack: the values end at the card's trailing edge.
                    Text(row.title)
                        .font(row.nutrient == .energy ? NinaFont.row.weight(.semibold) : NinaFont.row)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(text(row.per100, row))
                        .font(NinaFont.metricXS)
                        .monospacedDigit()
                    if servingTitle != nil {
                        Text(row.perServing.map { text($0, row) } ?? "–")
                            .font(NinaFont.metricXS)
                            .monospacedDigit()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLine(row, servingTitle: servingTitle))
            }
        }
        .padding(.vertical, NinaSpace.xs)
    }

    private func text(_ value: Double, _ row: PhotoFoodCard.Row) -> String {
        row.nutrient == .energy ? Fmt.energy(value) : Fmt.nutrient(value, .protein)
    }

    private func accessibilityLine(_ row: PhotoFoodCard.Row, servingTitle: String?) -> String {
        var line = "\(row.title): \(text(row.per100, row)) \(card.per100Title.lowercased())"
        if let perServing = row.perServing, let servingTitle {
            line += ", \(text(perServing, row)) \(servingTitle.lowercased())"
        }
        return line
    }

    // MARK: Amount

    private var amountSection: some View {
        Section {
            AmountPicker(record: record, language: app.language, amount: $amount)
            HStack(alignment: .firstTextBaseline) {
                Text("This amount")
                    .foregroundStyle(.secondary)
                Spacer(minLength: NinaSpace.s)
                Text("\(Fmt.energy(values.energy)) · \(Fmt.nutrient(values.protein, .protein)) protein")
                    .font(NinaFont.metricXS)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: values.energy))
            }
            .accessibilityElement(children: .combine)
        } header: {
            Text("Amount")
        }
        .ninaRowSurface()
    }

    // MARK: Other ways

    @ViewBuilder
    private var otherWaysSection: some View {
        if photoInsteadTitle != nil || offersNina {
            Section {
                if let photoInsteadTitle {
                    Button(photoInsteadTitle, systemImage: "camera", action: onPhotoInstead)
                        .ninaLink()
                }
                if offersNina {
                    Button("Ask Nina Instead", systemImage: "sparkles", action: onAskNina)
                        .ninaLink()
                }
            }
            .ninaRowSurface()
        }
    }

    // MARK: Adding

    private var mealBar: some View {
        PhotoMealBar(meals: mealButtons, energy: values.energy, isWorking: isAdding) { slot in
            add(to: slot)
        }
    }

    /// The target meal first, then the others in the person's order.
    private var mealButtons: [MealSlot] {
        LogReview.mealButtons(app.settings.meals.map(\.id), suggested: meal).map { app.settings.meal($0) }
    }

    /// Saves the product or label as an own food (not an own food: it is logged as it is) and logs
    /// the amount – one toast with Undo for both.
    private func add(to slot: String) {
        guard !isAdding, amount.total > 0 else { return }
        isAdding = true
        let store = app.store
        let status = app.defaultStatus(on: day)
        var newFood: Food?
        let logged: FoodRecord
        if let draft = card.draftToSave(name: name) {
            let food = store.saveFood(draft, source: card.isLabel ? .custom : .barcode,
                                      density: draft.unit == .milliliter ? card.density : nil)
            app.refresh()
            newFood = food
            logged = food.record
        } else if case .own(let ref) = card.source, let own = app.library.record(ref) {
            logged = own
        } else {
            isAdding = false
            app.toasts.show("This food isn't there any more – nothing was added", symbol: "questionmark.circle")
            return
        }
        let usual = store.remember(usualAmount: amount.total, for: logged)
        let entry = store.log(logged, amount: amount, day: day, meal: slot, status: status, source: "camera",
                              language: app.language)
        let undoLog = app.undoAdding([entry])
        let verb = status == .planned ? "Planned" : "Added"
        let model = app
        app.undoable("\(verb) \(entry.displayName) \(app.destination(day, slot, status)) · \(Fmt.energy(entry.energy))",
                     symbol: "checkmark.circle.fill") { [weak model] in
            undoLog()
            if let usual { model?.store.undo(usual) }
            if let newFood {
                model?.store.purge([newFood])
                model?.refresh()
            }
        }
        AppLog.info("Photo log: logged from \(card.isLabel ? "a label" : card.isOwn ? "an own food" : "Open Food Facts")",
                    category: "barcode")
        self.logged += 1
        onLogged()
    }
}

/// The Nutri-Score letter as Open Food Facts gives it: a neutral badge with an ⓘ – information,
/// never a verdict.
struct NutriScoreBadge: View {
    let score: NutriScore

    var body: some View {
        // Side by side where both fit on one line, else the source under the letter: the letter's
        // pill never squeezes into two lines beside it.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.xs) {
                pill
                source
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                pill
                source
            }
        }
    }

    private var pill: some View {
        Text("Nutri-Score \(score.letter)")
            .font(NinaFont.pill)
            .padding(.horizontal, NinaSpace.s)
            .padding(.vertical, NinaSpace.xxs)
            .background(NinaColor.inner, in: .capsule)
            .accessibilityLabel("Nutri-Score \(score.letter), from Open Food Facts")
    }

    private var source: some View {
        Text("from Open Food Facts").font(NinaFont.note).foregroundStyle(.secondary)
            .info("Nutri-Score", NutriScore.about)
    }
}

/// One tap per meal (the food camera's cards): the target meal prominent with the energy ("Add to
/// Lunch · 95 kcal"), the others in one row over it – smaller chips where the large ones don't
/// fit, else one "Add to Another Meal…" menu (stacked buttons covered the card). iPhone and iPad:
/// glass at the bottom; the Mac: a footer bar, Return adds to the first.
struct PhotoMealBar: View {
    let meals: [MealSlot]
    let energy: Double
    let isWorking: Bool
    let add: (String) -> Void

    private var others: [MealSlot] { Array(meals.dropFirst()) }

    var body: some View {
        if let first = meals.first {
            #if os(macOS)
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: NinaSpace.m) {
                    Spacer(minLength: 0)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: NinaSpace.s) {
                            ForEach(others) { slot in
                                Button("\(slot.emoji) \(slot.name)") { add(slot.id) }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel("Add to \(slot.name)")
                            }
                        }
                        .fixedSize()
                        othersMenu
                    }
                    primary(first)
                        .buttonStyle(.borderedProminent)
                        .tint(NinaColor.actionFill)
                }
                .padding(.horizontal, NinaSpace.xl)
                .padding(.vertical, NinaSpace.m)
            }
            .background(.bar)
            #else
            GlassEffectContainer(spacing: NinaSpace.s) {
                VStack(spacing: NinaSpace.s) {
                    if !others.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: NinaSpace.s) { chips(.large) }
                            HStack(spacing: NinaSpace.s) { chips(.regular) }
                            othersMenu
                                .ninaSecondaryAction()
                        }
                    }
                    primary(first)
                        .ninaPrimaryAction()
                }
            }
            .padding(.horizontal, NinaSpace.l)
            .padding(.top, NinaSpace.s)
            .padding(.bottom, NinaSpace.xs)
            #endif
        }
    }

    private func primary(_ slot: MealSlot) -> some View {
        Button {
            add(slot.id)
        } label: {
            // "Add to Lunch · 95 kcal"; at large text "Add to Lunch" / "95 kcal" (`AddToMealLabel`).
            AddToMealLabel(lead: "Add to \(slot.name)", energy: energy, isWorking: isWorking)
                .frame(maxWidth: .infinity)
        }
        .disabled(isWorking || energy.isNaN)
        .keyboardShortcut(.defaultAction)
    }

    #if !os(macOS)
    /// Glass like `ninaSecondaryAction`, at the size given (its `.large` can't be made smaller from
    /// outside).
    private func chips(_ size: ControlSize) -> some View {
        ForEach(others) { slot in
            Button {
                add(slot.id)
            } label: {
                Text("\(slot.emoji) \(slot.name)")
                    .font(NinaFont.pill)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(size)
            .disabled(isWorking)
            .accessibilityLabel("Add to \(slot.name)")
        }
    }
    #endif

    private var othersMenu: some View {
        Menu {
            ForEach(others) { slot in
                Button("\(slot.emoji) \(slot.name)") { add(slot.id) }
            }
        } label: {
            Text("Add to Another Meal\u{2026}")
                .font(NinaFont.pill)
                .frame(maxWidth: .infinity)
        }
        .menuStyle(.button)
        .disabled(isWorking)
        .accessibilityLabel("Add to another meal")
    }
}
