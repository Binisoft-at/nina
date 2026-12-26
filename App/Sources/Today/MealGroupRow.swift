import SwiftUI
import Observation
import BinisoftKit
import NinaCore

// Build 85 ("the breakfast, lunch and all should be collapsible – and a meal added as the whole
// meal, not all its parts"): the meal cards fold, and a saved meal logged in one go is ONE row on
// Today (NinaCore `MealRows`, `MealCollapse`).
// - A meal card folds with the chevron at the end of its header, or a tap on the header itself:
//   folded, it is the header alone (name, kcal, "2 items", "✓ Eaten"); Nina's own rows stay under
//   it. Per meal on this device (`nina.today.collapsedMeals`), not per day; open by default.
// - A logged saved meal's row: its name, its total kcal with P · C · F, "3 foods" (planned: the
//   time, partly eaten: how many are still planned) and a chevron that opens its foods under it,
//   indented, each the usual entry row. Closed by default; opened ones are remembered on this
//   device for a day (`nina.today.openGroups`). A tap opens Edit Meal; swipe for Eaten / Again,
//   Edit and Delete (all its foods, one toast, one Undo); drag it as a whole.
// The demo and the tour's practice page keep their own folds (never the device's).

/// What this device has folded on Today (`MealCollapse`).
@MainActor
@Observable
final class TodayFolds {
    /// This device's, kept in UserDefaults.
    static let live = TodayFolds(demo: false)
    /// The demo and the tour's practice page: starts open, keeps nothing.
    static let demo = TodayFolds(demo: true)

    static func current(_ app: AppModel) -> TodayFolds {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    let isDemo: Bool
    private(set) var meals: MealCollapse.Meals
    private(set) var groups: MealCollapse.OpenGroups

    init(demo: Bool) {
        isDemo = demo
        let defaults = UserDefaults.standard
        meals = MealCollapse.Meals(stored: demo ? "" : defaults.string(forKey: MealCollapse.mealsKey) ?? "")
        groups = MealCollapse.OpenGroups(stored: demo ? "" : defaults.string(forKey: MealCollapse.groupsKey) ?? "",
                                         today: DayKey.today())
    }

    func isCollapsed(_ meal: String) -> Bool {
        meals.isCollapsed(meal)
    }

    func setCollapsed(_ meal: String, _ collapsed: Bool) {
        var next = meals
        next.setCollapsed(meal, collapsed)
        guard next != meals else { return }
        meals = next
        guard !isDemo else { return }
        UserDefaults.standard.set(next.stored, forKey: MealCollapse.mealsKey)
    }

    func isOpen(_ key: String) -> Bool {
        groups.isOpen(key)
    }

    func setOpen(_ key: String, _ open: Bool, today: DayKey) {
        var next = groups
        next.setOpen(key, open, today: today)
        guard next != groups else { return }
        groups = next
        guard !isDemo else { return }
        UserDefaults.standard.set(next.stored, forKey: MealCollapse.groupsKey)
    }
}

/// The rows of Today's meal cards from the diary's entries (`MealRows`).
@MainActor
enum TodayMealRows {
    static func items(_ entries: [LogEntry]) -> [MealRows.Item] {
        entries.map { (entry: LogEntry) -> MealRows.Item in
            MealRows.Item(id: entry.uuid.uuidString, groupID: entry.groupID, meal: entry.meal, status: entry.entryStatus)
        }
    }

    /// A day's logged saved meals by their row's selection tag (`MealRows.Group.rowID`), each
    /// with its foods in diary order.
    static func groupParts(_ entries: [LogEntry]) -> [UUID: [LogEntry]] {
        var result: [UUID: [LogEntry]] = [:]
        for group in MealRows.groups(items(entries)) {
            result[group.rowID] = group.parts.map { entries[$0] }
        }
        return result
    }

    /// The entries behind tags of Today's list: an entry's own, and a saved meal's row (all its
    /// foods). In diary order, each once.
    static func entries(for ids: Set<UUID>, in entries: [LogEntry]) -> [LogEntry] {
        guard !ids.isEmpty else { return [] }
        var chosen = Set(entries.map(\.uuid).filter { ids.contains($0) })
        if chosen.count < ids.count {
            for (tag, parts) in groupParts(entries) where ids.contains(tag) {
                chosen.formUnion(parts.map(\.uuid))
            }
        }
        return entries.filter { chosen.contains($0.uuid) }
    }

    /// The tags of a day's saved-meal rows (the list's selection keeps them).
    static func groupTags(_ entries: [LogEntry]) -> Set<UUID> {
        Set(MealRows.groups(items(entries)).map(\.rowID))
    }
}

/// One logged saved meal of a meal card, as its row shows it.
struct TodayMealGroup: Identifiable {
    let group: MealRows.Group
    /// Its foods, in the meal's order.
    let parts: [LogEntry]
    /// Those still planned.
    let planned: [LogEntry]
    /// The saved meal's name (its foods' while the meal is deleted).
    let title: String
    /// The saved meal's own emoji; "" shows its first foods' badges.
    let emoji: String
    /// The total of its foods (skipped ones left out).
    let values: NutrientValues
    /// "3 foods", "3 foods · planned 18:30", "3 foods · 1 planned".
    let detail: String

    var id: String { group.id }

    /// All of it still planned: the row is planned (`MealRows.State.planned`).
    var isPlanned: Bool { group.state == .planned }

    /// `entries`: the meal's entries the group's indexes point into; `savedMeals` for its name.
    init(group: MealRows.Group, entries: [LogEntry], savedMeals: [Recipe]) {
        let found = group.parts.filter { entries.indices.contains($0) }.map { entries[$0] }
        let stillPlanned = group.planned.filter { entries.indices.contains($0) }.map { entries[$0] }
        let saved = group.mealRef.uuid.flatMap { (id: UUID) -> Recipe? in savedMeals.first { $0.uuid == id } }
        self.group = group
        parts = found
        planned = stillPlanned
        title = MealRows.title(savedName: saved?.displayName, partNames: found.map(\.displayName))
        emoji = saved?.emoji.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        values = NutrientValues.sum(group.counted.filter { entries.indices.contains($0) }.map { entries[$0].values })
        detail = MealRows.detail(group, plannedTime: stillPlanned.first.map { Fmt.time($0.time) })
    }

    /// What a drag of the row carries: all its foods, named by the meal for other apps.
    var drag: NinaEntryDrag {
        NinaEntryDrag(entries: parts, text: "\(title) · \(Fmt.energy(values.energy))")
    }
}

/// A logged saved meal's row (§5.3's entry row, for a whole meal): its badge (the meal's emoji, or
/// two of its foods' badges), the name over "3 foods", the kcal over "P · C · F", and the chevron
/// that opens its foods under it. All of it planned: a dashed circle first that eats it all (✓ for
/// a moment, then eaten), the kcal in the quiet colour. At the accessibility sizes the numbers move
/// under the name.
struct MealGroupRow: View {
    let group: TodayMealGroup
    let isOpen: Bool
    let toggle: () -> Void
    let confirm: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The dashed circle was tapped: ✓ for a moment, then the planned foods are eaten.
    @State private var ticked = false

    /// How far the opened foods move in under the row.
    static let indent: CGFloat = NinaSpace.xxl
    /// The chevron's room (its tap area is the row's height).
    private static let chevronWidth: CGFloat = 24

    init(group: TodayMealGroup, isOpen: Bool, toggle: @escaping () -> Void, confirm: @escaping () -> Void) {
        self.group = group
        self.isOpen = isOpen
        self.toggle = toggle
        self.confirm = confirm
    }

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            if group.isPlanned {
                confirmButton
            }
            MealGroupBadge(emoji: group.emoji, parts: group.parts)
                // The row's line starts with the name, as on an entry row.
                .alignmentGuide(.listRowSeparatorLeading) { (dimensions: ViewDimensions) -> CGFloat in
                    dimensions[HorizontalAlignment.trailing] + NinaSpace.m
                }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titles
                    numbers(alignment: .leading)
                }
                Spacer(minLength: 0)
            } else if group.isPlanned {
                plannedColumn
            } else {
                titles
                    .layoutPriority(1)
                Spacer(minLength: NinaSpace.s)
                numbers(alignment: .trailing)
            }
            chevron
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        // Eaten (or undone): the circle starts dashed again next time.
        .onChange(of: group.isPlanned) { ticked = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityHint("Opens Edit Meal. Use the Expand action to see its foods.")
        .accessibilityActions {
            Button(isOpen ? "Collapse" : "Expand", action: toggle)
            if !group.planned.isEmpty {
                Button("Mark as Eaten", action: confirm)
            }
        }
    }

    /// The dashed circle of a planned meal: 28 pt in a 44 pt target, as on a planned entry.
    private var confirmButton: some View {
        Button {
            guard !ticked else { return }
            ticked = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                confirm()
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
        .padding(.horizontal, -NinaSpace.s)
        .accessibilityLabel("Mark as eaten")
    }

    /// The chevron: the meal's foods under the row, or put away. Down while closed, up while open
    /// (as the coach card's).
    private var chevron: some View {
        Button(action: toggle) {
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .frame(minWidth: MealGroupRow.chevronWidth, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .padding(.trailing, -NinaSpace.xs)
        .help(isOpen ? "Hide the foods of \(group.title)" : "Show the foods of \(group.title)")
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            nameText
            detailText
        }
    }

    private var nameText: some View {
        Text(group.title)
            .font(NinaFont.row)
            .foregroundStyle(.primary)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
    }

    private var detailText: some View {
        Text(group.detail)
            .font(NinaFont.rowDetail)
            .foregroundStyle(.secondary)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : (group.isPlanned ? 2 : 1))
    }

    /// A planned meal below the accessibility sizes: the name with its kcal, then "3 foods ·
    /// planned 18:30" and the macros across the row (next to the circle the detail was cut).
    private var plannedColumn: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                nameText
                    .layoutPriority(1)
                Spacer(minLength: NinaSpace.s)
                energyText
                    .lineLimit(1)
                    .fixedSize()
            }
            detailText
            macroLine
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func numbers(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: NinaSpace.xxs) {
            energyText
            macroLine
                .font(NinaFont.metricXS)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    /// The meal's kcal, quiet while all of it is planned.
    private var energyText: some View {
        Text(Fmt.energy(group.values.energy, showUnit: false))
            .font(NinaFont.metricS)
            .foregroundStyle(group.isPlanned ? Color.secondary : Color.primary)
    }

    /// "P 34 · C 50 · F 19", as on an entry row.
    private var macroLine: Text {
        let values = group.values
        let p = Fmt.number(values.protein), c = Fmt.number(values.carbs), f = Fmt.number(values.fat)
        return Text("P \(p) · C \(c) · F \(f)")
    }

    /// "Usual breakfast, saved meal, 3 foods, 512 kilocalories, protein 30 grams, carbs 60 grams,
    /// fat 14 grams".
    private var spokenText: String {
        let values = group.values
        var parts = [group.title, "saved meal", group.detail.replacingOccurrences(of: "\u{00A0}", with: " ")]
        parts.append("\(Fmt.energy(values.energy, showUnit: false)) kilocalories")
        parts.append("protein \(MealGroupRow.grams(values.protein)), carbs \(MealGroupRow.grams(values.carbs)), fat \(MealGroupRow.grams(values.fat))")
        return parts.joined(separator: ", ")
    }

    private static func grams(_ value: Double) -> String {
        let text = Fmt.number(value)
        return value.rounded() == 1 ? "\(text) gram" : "\(text) grams"
    }
}

/// A saved meal's badge on its row, as large as a food's (40 pt, growing with the text): its own
/// emoji on the inner surface, else its first two foods' badges, the first over the second on a
/// ring in the card's colour. Decorative: the name next to it says what it is.
struct MealGroupBadge: View {
    let emoji: String
    let parts: [LogEntry]

    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = NinaBadge.row

    /// Each food's badge in the pair.
    private static let small: CGFloat = 28

    init(emoji: String, parts: [LogEntry]) {
        self.emoji = emoji
        self.parts = parts
    }

    private var side: CGFloat { NinaBadge.side(NinaBadge.row, scaled: scaled) }

    var body: some View {
        if !emoji.isEmpty || parts.isEmpty {
            SymbolBadge(emoji.isEmpty ? "🍱" : emoji, size: NinaBadge.row)
        } else {
            pair
        }
    }

    private var pair: some View {
        let ring = side * MealGroupBadge.small / NinaBadge.row + 3
        return ZStack(alignment: .topLeading) {
            if parts.count > 1 {
                CategoryBadge(category: parts[1].foodCategory, emoji: parts[1].foodEmoji, size: MealGroupBadge.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            CategoryBadge(category: parts[0].foodCategory, emoji: parts[0].foodEmoji, size: MealGroupBadge.small)
                .padding(1.5)
                .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.badge(ring), style: .continuous))
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

// MARK: - Actions on a whole logged meal

extension AppModel {
    /// "Delete" on a logged saved meal's row: all its foods to Recently Deleted – one toast, one
    /// Undo that puts them all back as they were.
    func trashSavedMeal(_ parts: [LogEntry], name: String) {
        guard !parts.isEmpty else { return }
        let change = store.trashEntries(parts)
        undoable("Deleted \u{201C}\(name)\u{201D}", symbol: "trash.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// "Again" on a logged saved meal's row: the same foods once more, now – into the meal of the
    /// hour, as a row does – as one more log of that meal (one row again, `copySavedMeal`). One
    /// toast, one Undo.
    func logSavedMealAgain(_ parts: [LogEntry], name: String) {
        guard !parts.isEmpty else { return }
        let copies = store.copySavedMeal(parts, to: today, meal: store.suggestedMeal().id)
        guard !copies.isEmpty else { return }
        let energy = copies.map(\.energy).reduce(0, +)
        undoable("Logged \(name) again · \(Fmt.energy(energy))", symbol: "arrow.clockwise.circle.fill",
                 undo: undoAdding(copies))
    }
}
