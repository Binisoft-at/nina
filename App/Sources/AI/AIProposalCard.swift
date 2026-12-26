import SwiftUI
import BinisoftKit
import NinaCore

/// An Ask Nina preview (`propose_changes`): per day its meals and foods with kcal and protein,
/// carbs and fat, the day's total before → after against its goal, new foods and meals (an
/// estimate is marked), and what was left out and why. Each line can be unticked; Confirm saves
/// what is ticked in one go with one Undo, Not Now saves nothing. Afterwards the card says what
/// happened.
struct AIProposalCard: View {
    let proposal: AIProposal
    let ask: AskNina

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isPending: Bool { proposal.state == .pending }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.l) {
            header
            if !proposal.note.isEmpty {
                Text(proposal.note)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(proposal.days) { day in
                AIProposalDay(day: day, proposal: proposal, ask: ask)
            }
            if !proposal.foods.isEmpty || !proposal.meals.isEmpty {
                newThings
            }
            if !proposal.fills.isEmpty {
                fills
            }
            if !proposal.notes.isEmpty {
                leftOut
            }
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Label("Preview", systemImage: "sparkles")
                .font(NinaFont.cardTitle)
                .foregroundStyle(NinaColor.accentInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: NinaSpace.s)
            StatusPill(tone: tone, text: stateText)
        }
    }

    private var tone: NinaTone {
        switch proposal.state {
        case .pending: .neutral
        case .confirmed: .onTrack
        case .declined, .undone: .neutral
        }
    }

    private var stateText: String {
        switch proposal.state {
        case .pending: "Not saved yet"
        case .confirmed: "Saved"
        case .declined: "Not saved"
        case .undone: "Undone"
        }
    }

    // MARK: New foods and meals

    private var newThings: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text("New in your foods")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            ForEach(proposal.foods) { food in
                AIProposalTick(isOn: food.isIncluded, isEnabled: isPending, label: food.name) {
                    ask.setIncluded(food.id, !food.isIncluded, in: proposal.id)
                } content: {
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        AIProposalName(name: food.name, isEstimate: food.isEstimate)
                        Text("Per 100 \(food.unit.symbol): " + AIProposalText.macros(food.per100))
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            ForEach(proposal.meals) { meal in
                AIProposalTick(isOn: meal.isIncluded, isEnabled: isPending, label: meal.name) {
                    ask.setIncluded(meal.id, !meal.isIncluded, in: proposal.id)
                } content: {
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        Text(meal.name)
                            .font(NinaFont.row)
                        Text((meal.kind == .recipe ? "Recipe · per serving: " : "Saved meal · ")
                             + AIProposalText.macros(meal.kind == .recipe ? meal.perServing : meal.totals))
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                        Text(meal.parts.map(\.name).joined(separator: ", "))
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
        }
        .ninaInner()
    }

    // MARK: Values filled in (Build 85)

    /// "Fill in 8 values for Skyr, Oats and 2 more foods": one tick per food, what it gets per 100 g.
    /// Only values the food lacks; the ones it has stay.
    private var fills: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text(AIAssistant.fillsTitle(proposal.fills) ?? "")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(proposal.fills) { fill in
                AIProposalTick(isOn: fill.isIncluded, isEnabled: isPending, label: fill.name) {
                    ask.setIncluded(fill.id, !fill.isIncluded, in: proposal.id)
                } content: {
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        AIProposalName(name: fill.brand.isEmpty ? fill.name : fill.name + " · " + fill.brand, isEstimate: true)
                        Text("Per 100 \(fill.unit.symbol): " + AIAssistant.fillDetail(fill.values))
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text("Only missing values are added – what the foods have stays as it is.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .ninaInner()
    }

    private var leftOut: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Label("Left out", systemImage: "info.circle")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            ForEach(proposal.notes, id: \.self) { note in
                Text(note)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Confirm

    /// "Saves 6 entries on Fri, Dec 25 and Sat, Dec 26." – the days as the rest of the app writes
    /// them; the assistant hears the fixed form (`AIAssistant.confirmedText`).
    private func savesText(_ selection: AIProposal.Selection) -> String {
        guard !selection.isEmpty else { return "Nothing ticked." }
        return "Saves " + AIAssistant.summary(selection, dayName: { Fmt.weekdayDay($0) }) + "."
    }

    @ViewBuilder
    private var footer: some View {
        switch proposal.state {
        case .pending:
            let selection = proposal.selection()
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                Text(savesText(selection))
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if typeSize.isAccessibilitySize {
                    // Stacked at the accessibility sizes, both full width: side by side "Not Now"
                    // was squeezed into two lines in a near-circle next to Confirm.
                    VStack(spacing: NinaSpace.s) {
                        confirmButton(isEnabled: !selection.isEmpty)
                        notNowButton(fullWidth: true)
                    }
                } else {
                    HStack(spacing: NinaSpace.m) {
                        notNowButton(fullWidth: false)
                            .fixedSize()
                        confirmButton(isEnabled: !selection.isEmpty)
                    }
                }
            }
        case .confirmed:
            confirmedFooter
        case .declined:
            Label("Nothing was saved.", systemImage: "xmark.circle")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
        case .undone:
            Label("Undone – nothing from this preview is saved.", systemImage: "arrow.uturn.backward.circle")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
        }
    }

    /// What was saved ("Saved 4 entries and 1 new food."), that amounts can still change, and –
    /// with the buddy shown (Settings: compact or full), on the preview saved last – Nina, who nods
    /// once right after the save.
    private var confirmedFooter: some View {
        let showsBuddy = ask.lastSaved == proposal.id && BuddyPresence.current(app).showsFigure
            && !typeSize.isAccessibilitySize
        return HStack(alignment: .top, spacing: NinaSpace.s) {
            if showsBuddy {
                AIConfirmedBuddy(proposalID: proposal.id, ask: ask)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Label(proposal.outcome.isEmpty ? "Saved." : proposal.outcome, systemImage: "checkmark.circle.fill")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(NinaColor.accentInk)
                    .fixedSize(horizontal: false, vertical: true)
                if proposal.selection().entries > 0 {
                    Text(AIProposalText.changeAnyTime)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func confirmButton(isEnabled: Bool) -> some View {
        Button {
            ask.confirm(proposal.id, app: app)
        } label: {
            NinaButtonLabel("Confirm", symbol: "checkmark")
                .frame(maxWidth: .infinity)
        }
        .ninaPrimaryAction()
        .disabled(!isEnabled)
    }

    /// One line; full width when stacked under Confirm.
    private func notNowButton(fullWidth: Bool) -> some View {
        Button {
            ask.decline(proposal.id)
        } label: {
            Text("Not Now")
                .lineLimit(1)
                .frame(maxWidth: fullWidth ? CGFloat.infinity : nil)
        }
        .ninaSecondaryAction()
    }
}

/// One day of a preview: its meals, the water, and the day's total before → after.
private struct AIProposalDay: View {
    let day: AIProposal.Day
    let proposal: AIProposal
    let ask: AskNina

    @Environment(AppModel.self) private var app

    var body: some View {
        let after = proposal.after(day)
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.dayTitle(day.day, today: app.today))
                    .font(NinaFont.cardTitle)
                    .accessibilityAddTraits(.isHeader)
                if let type = day.dayType {
                    Text(type)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            AIProposalTotals(day: day, after: after)
            ForEach(day.groups) { group in
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    Text(group.emoji.isEmpty ? group.name : group.emoji + " " + group.name)
                        .font(NinaFont.label)
                        .foregroundStyle(.secondary)
                    ForEach(group.items) { item in
                        AIProposalTick(isOn: item.isIncluded, isEnabled: proposal.state == .pending, label: item.name) {
                            ask.setIncluded(item.id, !item.isIncluded, in: proposal.id)
                        } content: {
                            AIProposalItemRow(item: item, isApplied: proposal.applies(item))
                        }
                    }
                }
            }
            ForEach(day.water) { water in
                AIProposalTick(isOn: water.isIncluded, isEnabled: proposal.state == .pending, label: "Water") {
                    ask.setIncluded(water.id, !water.isIncluded, in: proposal.id)
                } content: {
                    HStack {
                        Label("Water", systemImage: "drop.fill")
                            .foregroundStyle(NinaColor.waterInk)
                        Spacer(minLength: NinaSpace.s)
                        Text("+" + Fmt.milliliters(water.milliliters))
                            .monospacedDigit()
                    }
                    .font(NinaFont.row)
                }
            }
        }
        .ninaInner()
    }
}

/// "1,180 → 2,372 kcal of 2,400 · protein 158 of 160 g" with a thin bar.
private struct AIProposalTotals: View {
    let day: AIProposal.Day
    let after: NutrientValues

    var body: some View {
        let before = day.before[.energy] ?? 0
        let energy = after[.energy] ?? 0
        let protein = after[.protein] ?? 0
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                if before > 0 {
                    Text(Fmt.energy(before, showUnit: false))
                        .foregroundStyle(.secondary)
                    Image(systemName: "arrow.right")
                        .font(NinaFont.micro)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Text(Fmt.energy(energy))
                    .font(NinaFont.metricXS)
                if day.goalEnergy > 0 {
                    Text("of " + Fmt.energy(day.goalEnergy, showUnit: false))
                        .foregroundStyle(.secondary)
                }
            }
            .font(NinaFont.rowDetail)
            if day.goalEnergy > 0 {
                ProgressView(value: min(energy / day.goalEnergy, 1))
                    .tint(energy > day.goalEnergy * 1.1 ? NinaColor.outside : NinaColor.accent)
                    .accessibilityHidden(true)
            }
            Text(day.goalProtein > 0
                 ? "Protein \(Fmt.number(protein)) of \(Fmt.number(day.goalProtein)) g · carbs \(Fmt.number(after[.carbs] ?? 0)) g · fat \(Fmt.number(after[.fat] ?? 0)) g"
                 : AIProposalText.macros(after))
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(before: before, energy: energy, protein: protein))
    }

    private func accessibilityText(before: Double, energy: Double, protein: Double) -> String {
        var text = before > 0 ? "From \(Fmt.energy(before)) to \(Fmt.energy(energy))" : Fmt.energy(energy)
        if day.goalEnergy > 0 { text += " of \(Fmt.energy(day.goalEnergy))" }
        if day.goalProtein > 0 { text += ", protein \(Fmt.number(protein)) of \(Fmt.number(day.goalProtein)) grams" }
        return text
    }
}

/// A preview line: the name and its amount and macros, the kcal on the right – under them at the
/// accessibility sizes, so the name gets the card's full width (beside it, the kcal squeezed the
/// name's column and pushed the chat past the screen's edges).
private struct AIProposalItemRow: View {
    let item: AIProposal.Item
    let isApplied: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout: AnyLayout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: NinaSpace.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: NinaSpace.s))
        layout {
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                AIProposalName(name: item.name, isEstimate: item.isEstimate)
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            if !stacked { Spacer(minLength: NinaSpace.s) }
            Text(Fmt.energy(item.nutrients[.energy] ?? 0))
                .font(NinaFont.metricXS)
                .foregroundStyle(isApplied ? .primary : .secondary)
        }
        .opacity(isApplied ? 1 : 0.55)
    }

    private var detail: String {
        var parts = [Fmt.amount(item.amount.text)]
        parts.append("P\u{00A0}\(Fmt.number(item.nutrients[.protein] ?? 0))\u{00A0}· C\u{00A0}\(Fmt.number(item.nutrients[.carbs] ?? 0))\u{00A0}· F\u{00A0}\(Fmt.number(item.nutrients[.fat] ?? 0))\u{00A0}g")
        if item.status == .planned { parts.append("planned") }
        // No-break spaces inside each part ("F 0 g") and before each dot: a wrapped line breaks only
        // after a "·", so no line starts with "·" and no letter is left without its number.
        return parts.joined(separator: "\u{00A0}· ")
    }
}

/// A preview line's name, with "✦ Estimate" on its first line when Nina estimated the values
/// (centred beside a name on two lines, the tag floated between them). At the accessibility
/// sizes the tag goes under the name: beside it, the tag's fixed width pushed the chat past the
/// screen's edges.
private struct AIProposalName: View {
    let name: String
    let isEstimate: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout: AnyLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: NinaSpace.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: NinaSpace.xs))
        layout {
            Text(name)
                .font(NinaFont.row)
                .layoutPriority(1)
            if isEstimate { AIEstimateTag() }
        }
    }
}

/// A tick in front of a preview line (a checkbox on every platform).
private struct AIProposalTick<Content: View>: View {
    let isOn: Bool
    let isEnabled: Bool
    let label: String
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? NinaColor.accent : Color.secondary)
                    .font(NinaFont.row)
                    .opacity(isEnabled ? 1 : 0.5)
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityHint(isEnabled ? (isOn ? "Leaves \(label) out" : "Adds \(label) back") : "")
    }
}

/// "✦ Estimate": nutrients Nina estimated (no label given) – the one estimate tag, in Ask Nina's
/// preview and on a diary entry whose food Nina made from words (until it is edited, DayParts'
/// `EntryRow`): accent ink on an accent tint.
struct AIEstimateTag: View {
    var body: some View {
        HStack(spacing: NinaSpace.xxs) {
            Image(systemName: "sparkles")
            Text("Estimate")
        }
        .font(NinaFont.micro)
        .foregroundStyle(NinaColor.accentInk)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, NinaSpace.xs + 1)
        .padding(.vertical, NinaSpace.xxs)
        .ninaTinted(NinaColor.accent, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("estimated values")
    }
}

/// Nina beside a confirmed preview (a decorative 28 pt circle): one nod right after the save that
/// confirmed it (`AskNina.takeNod(for:)`) – not when the chat opens again later. Still with Reduce
/// Motion (`NinaBuddyAvatar`).
struct AIConfirmedBuddy: View {
    let proposalID: String
    let ask: AskNina

    @State private var nods = 0

    var body: some View {
        NinaBuddyAvatar(size: 28, shape: .circle, celebrate: nods)
            .onAppear {
                // The avatar draws once with 0, then the change plays the nod.
                if ask.takeNod(for: proposalID) { nods += 1 }
            }
    }
}

enum AIProposalText {
    /// Under "Saved …" when the preview put food in the diary.
    static let changeAnyTime = "You can change amounts any time."

    /// "72 kcal · P 9 · C 5 · F 1.6 g"
    static func macros(_ values: NutrientValues) -> String {
        "\(Fmt.energy(values[.energy] ?? 0)) · P \(Fmt.number(values[.protein] ?? 0, decimals: 1)) · C \(Fmt.number(values[.carbs] ?? 0, decimals: 1)) · F \(Fmt.number(values[.fat] ?? 0, decimals: 1)) g"
    }
}
