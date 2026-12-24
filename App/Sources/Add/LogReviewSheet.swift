import SwiftUI
import BinisoftKit
import NinaCore

/// Round 10 (owner answer q6, docs/AI.md → "Review before adding"): Nina's suggestion before
/// anything is added – a typed quick log, a meal photo or a check-in (`QuickLog`'s `.review` job,
/// NinaCore `LogReview`).
///
/// - Header: Nina's one line, what it came from ("From “…”", your photo – with its picture –, your
///   check-in) and what Nina left out.
/// - Rows (LogReviewRows.swift): name, ✦ Estimate / Edited / where the food is from, the amount
///   (− amount +, the unit where the food has portions), kcal and P / C / F (tap to type them), the
///   meal (several meals), remove (×, swipe, with Undo), back to Nina's suggestion.
/// - Totals and "left after this" for the day – the plan's targets, never Apple Health's activity
///   bonus.
/// - Bottom: one tap adds everything to a meal ("Add to Lunch", the suggested meal first and
///   prominent; the others beside it) – or, when the items keep meals of their own (a check-in),
///   "Add" keeps them and the meal buttons put everything into one. Cancel adds nothing (Undo in
///   the toast); swiping the sheet away keeps the suggestion waiting with its edits.
struct LogReviewSheet: View {
    let jobID: UUID

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Add or Cancel went through: the sheet keeps showing what it had while it closes.
    @State private var closing = false
    @State private var last: LogReview?

    init(jobID: UUID) {
        self.jobID = jobID
    }

    private var quickLog: QuickLog { QuickLog.current(app) }
    private var review: LogReview? { quickLog.review(for: jobID) }
    private var shown: LogReview? { review ?? (closing ? last : nil) }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Nina's suggestion")
                .inlineNavigationTitle()
                #if os(macOS)
                .safeAreaInset(edge: .bottom, spacing: 0) { macFooter }
                #else
                .toolbar { toolbar }
                .safeAreaBar(edge: .bottom) { phoneBar }
                #endif
        }
        .sheetFrame(minWidth: 560, minHeight: 620)
        .onAppear {
            last = review
            quickLog.refreshDays(jobID, app: app)
        }
        .onChange(of: review) { _, newValue in
            if let newValue { last = newValue }
        }
        // Logged elsewhere meanwhile (another device, the watch): "left after this" follows.
        .onChange(of: app.dataVersion) { _, _ in
            quickLog.refreshDays(jobID, app: app)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let review = shown {
            list(review)
        } else {
            NinaEmptyState("Nothing waiting", message: "This suggestion was added, cancelled or is more than a day old.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(_ review: LogReview) -> some View {
        List {
            headerSection(review)
            ForEach(LogReviewGroup.groups(review, meals: app.settings.meals), id: \.id) { group in
                Section {
                    ForEach(group.items) { item in
                        LogReviewRow(item: item, review: review, showsMeal: review.keepsOwnMeals,
                                     update: { change in quickLog.update(jobID, change) },
                                     remove: { remove(item) })
                    }
                } header: {
                    Text(groupTitle(group))
                }
                .ninaRowSurface()
            }
            if !review.water.isEmpty {
                waterSection(review)
            }
            totalsSection(review)
        }
        .ninaListSurface()
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    // MARK: Header

    private func headerSection(_ review: LogReview) -> some View {
        Section {
            HStack(alignment: .top, spacing: NinaSpace.m) {
                if let thumbnail = quickLog.thumbnail(for: jobID) {
                    LogReviewThumbnail(data: thumbnail)
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    Text(originText(review))
                        .font(NinaFont.rowDetail.weight(.semibold))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if !review.note.isEmpty {
                        Label {
                            Text(review.note)
                        } icon: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(NinaColor.accentInk)
                        }
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(Array(review.leftOut.enumerated()), id: \.offset) { _, line in
                        Label {
                            Text(line)
                        } icon: {
                            Image(systemName: "minus.circle")
                        }
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Nothing is added until you tap Add. Change anything first.")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
        // On the screen, not a card (as Adjust & Log's header).
        .listRowBackground(Color.clear)
    }

    /// "From “2 Semmeln und ein Verlängerter”", "From your photo", "From your check-in".
    private func originText(_ review: LogReview) -> String {
        switch review.origin {
        case .photo: return "From your photo"
        case .call: return "From your check-in"
        case .typed:
            let text = quickLog.job(jobID)?.request.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? "From what you typed" : "From \u{201C}\(text)\u{201D}"
        }
    }

    /// "🍝 Lunch · Today", "🍝 Lunch" (the day once, when every item is on the target day).
    private func groupTitle(_ group: LogReviewGroup) -> String {
        let slot = app.settings.meal(group.meal)
        let day = Fmt.dayTitle(group.day, today: app.today)
        return "\(slot.emoji) \(slot.name) \u{00B7} \(day)"
    }

    // MARK: Water

    private func waterSection(_ review: LogReview) -> some View {
        Section {
            ForEach(review.water) { water in
                HStack(spacing: NinaSpace.s) {
                    Image(systemName: "drop.fill")
                        .foregroundStyle(NinaColor.waterInk)
                        .frame(width: NinaSpace.xxl)
                        .accessibilityHidden(true)
                    Text(Fmt.milliliters(water.milliliters) + " water")
                        .font(NinaFont.row)
                    Spacer(minLength: NinaSpace.s)
                    Button {
                        remove(water: water)
                    } label: {
                        Image(systemName: "xmark")
                            .font(NinaFont.label)
                            .foregroundStyle(Color.secondary)
                            .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove water")
                }
                .swipeActions(edge: .trailing) {
                    Button("Remove", systemImage: "trash", role: .destructive) { remove(water: water) }
                }
            }
        } header: {
            Text("Water")
        }
        .ninaRowSurface()
    }

    // MARK: Totals

    private func totalsSection(_ review: LogReview) -> some View {
        let totals = review.totals
        return Section {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    MetricText(value: Fmt.energy(totals.energy, showUnit: false), unit: "kcal", font: NinaFont.metricM,
                               numericValue: totals.energy)
                    Spacer(minLength: NinaSpace.s)
                    Text(review.countText)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                }
                LogReviewMacros(values: totals)
                ForEach(review.reviewDays, id: \.self) { day in
                    if let left = review.left(on: day) {
                        Text(leftLine(left, day: day, review: review))
                            .font(NinaFont.rowDetail)
                            .foregroundStyle(left.energy < 0 ? NinaColor.outsideInk : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.vertical, NinaSpace.xs)
            .accessibilityElement(children: .combine)
        } header: {
            Text("Total")
        } footer: {
            Text("Left after this counts your plan's targets – not the activity bonus from Apple Health.")
        }
        .ninaRowSurface()
    }

    /// "812 kcal left after this · 40 g protein to go" (another day than today names it first).
    private func leftLine(_ left: LogReview.Left, day: DayKey, review: LogReview) -> String {
        let text = LogReview.leftText(left, energy: { Fmt.energy($0) }, number: { Fmt.number($0) })
        guard review.reviewDays.count > 1 || day != app.today else { return text }
        return "\(Fmt.dayTitle(day, today: app.today)): \(text)"
    }

    // MARK: Actions

    /// The meals the buttons offer: the suggested one first.
    private func mealButtons(_ review: LogReview) -> [MealSlot] {
        let ids = LogReview.mealButtons(app.settings.meals.map(\.id), suggested: review.suggestedMeal)
        return ids.map { app.settings.meal($0) }
    }

    /// "Add to Lunch · 412 kcal", or "Add · 1,240 kcal" when the items keep their own meals.
    private func primaryTitle(_ review: LogReview) -> String {
        let energy = Fmt.energy(review.totals.energy)
        guard !review.keepsOwnMeals else { return "Add \u{00B7} \(energy)" }
        return "Add to \(app.settings.meal(review.suggestedMeal).name) \u{00B7} \(energy)"
    }

    private func addPrimary() {
        guard let review else { return }
        closing = true
        let added = review.keepsOwnMeals ? quickLog.add(jobID, app: app) : quickLog.add(jobID, toMeal: review.suggestedMeal, app: app)
        if added { dismiss() } else { closing = false }
    }

    private func add(to meal: String) {
        closing = true
        if quickLog.add(jobID, toMeal: meal, app: app) { dismiss() } else { closing = false }
    }

    private func cancel() {
        closing = true
        if review != nil { quickLog.discard(jobID, app: app) }
        dismiss()
    }

    private func remove(_ item: LogReview.Item) {
        var removed: LogReview.Removed?
        quickLog.update(jobID) { removed = $0.remove(item.id) }
        guard let removed else { return }
        let id = jobID
        let log = quickLog
        app.toasts.show("Removed \u{201C}\(item.name)\u{201D}", symbol: "trash") {
            log.update(id) { $0.restore(removed) }
        }
    }

    private func remove(water: LogReview.Water) {
        var removed: LogReview.Removed?
        quickLog.update(jobID) { removed = $0.remove(water.id) }
        guard let removed else { return }
        let id = jobID
        let log = quickLog
        app.toasts.show("Removed the water", symbol: "trash") {
            log.update(id) { $0.restore(removed) }
        }
    }

    #if !os(macOS)
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", action: cancel)
                .accessibilityHint("Adds nothing. Undo brings the suggestion back.")
        }
    }

    /// The meal buttons over the primary one; at large text one under the other.
    @ViewBuilder
    private var phoneBar: some View {
        if let review = shown, !review.isEmpty {
            let slots = mealButtons(review)
            let others = review.keepsOwnMeals ? slots : Array(slots.dropFirst())
            GlassEffectContainer(spacing: NinaSpace.s) {
                VStack(spacing: NinaSpace.s) {
                    if !others.isEmpty {
                        // At the accessibility sizes the other meals go into one menu: three or four
                        // stacked buttons would cover most of the list.
                        if typeSize.isAccessibilitySize, others.count > 1 {
                            otherMealsMenu(others, review: review)
                        } else {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: NinaSpace.s) { mealChips(others, review: review) }
                                VStack(spacing: NinaSpace.s) { mealChips(others, review: review) }
                            }
                        }
                    }
                    Button(action: addPrimary) {
                        NinaButtonLabel(primaryTitle(review), symbol: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .ninaPrimaryAction()
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, NinaSpace.l)
            .padding(.top, NinaSpace.s)
            .padding(.bottom, NinaSpace.xs)
        }
    }

    /// "Add All To…" with the meals (the accessibility sizes).
    private func otherMealsMenu(_ slots: [MealSlot], review: LogReview) -> some View {
        Menu {
            ForEach(slots) { slot in
                Button("\(slot.emoji) \(slot.name)") { add(to: slot.id) }
            }
        } label: {
            Text(review.keepsOwnMeals ? "Add All To\u{2026}" : "Add To Another Meal\u{2026}")
                .font(NinaFont.pill)
                .frame(maxWidth: .infinity)
        }
        .menuStyle(.button)
        .ninaSecondaryAction()
        .accessibilityLabel("Add everything to another meal")
    }

    /// "🥐 Breakfast", "🍝 Dinner": every item into that meal, added at once.
    private func mealChips(_ slots: [MealSlot], review: LogReview) -> some View {
        ForEach(slots) { slot in
            Button {
                add(to: slot.id)
            } label: {
                Text("\(slot.emoji) \(slot.name)")
                    .font(NinaFont.pill)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .ninaSecondaryAction()
            .accessibilityLabel("Add everything to \(slot.name)")
        }
    }
    #endif

    #if os(macOS)
    /// Cancel (Esc) · "Add to" the other meals · the primary (Return).
    @ViewBuilder
    private var macFooter: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: NinaSpace.m) {
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: 0)
                if let review = shown, !review.isEmpty {
                    let slots = mealButtons(review)
                    let others = review.keepsOwnMeals ? slots : Array(slots.dropFirst())
                    if !others.isEmpty {
                        // One click per meal where the buttons fit, else one menu.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: NinaSpace.s) {
                                ForEach(others) { slot in
                                    Button("\(slot.emoji) \(slot.name)") { add(to: slot.id) }
                                        .buttonStyle(.bordered)
                                        .accessibilityLabel("Add everything to \(slot.name)")
                                }
                            }
                            .fixedSize()
                            Menu {
                                ForEach(others) { slot in
                                    Button("\(slot.emoji) \(slot.name)") { add(to: slot.id) }
                                }
                            } label: {
                                Text(review.keepsOwnMeals ? "Add All To" : "Add To")
                            }
                            .fixedSize()
                            .accessibilityLabel("Add everything to another meal")
                        }
                    }
                    Button(action: addPrimary) {
                        NinaButtonLabel(primaryTitle(review), symbol: "plus")
                    }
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
    #endif
}

/// The review's items by day and meal, in day order and the person's meal order.
struct LogReviewGroup: Identifiable {
    let day: DayKey
    let meal: String
    let items: [LogReview.Item]

    var id: String { "\(day.rawValue)|\(meal)" }

    static func groups(_ review: LogReview, meals: [MealSlot]) -> [LogReviewGroup] {
        let order = Dictionary(meals.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var keys: [String] = []
        var grouped: [String: [LogReview.Item]] = [:]
        for item in review.items {
            let key = "\(item.day.rawValue)|\(item.meal)"
            if grouped[key] == nil { keys.append(key) }
            grouped[key, default: []].append(item)
        }
        let groups = keys.compactMap { key -> LogReviewGroup? in
            guard let items = grouped[key], let first = items.first else { return nil }
            return LogReviewGroup(day: first.day, meal: first.meal, items: items)
        }
        return groups.sorted { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            return (order[lhs.meal] ?? Int.max) < (order[rhs.meal] ?? Int.max)
        }
    }
}
