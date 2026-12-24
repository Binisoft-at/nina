import SwiftUI
import NinaCore

// The gallery's token sections (colours, nutrients, type, layout) and the pills and buttons.

// MARK: - Swatches

/// What a swatch's contrast is measured against.
enum GalleryCheck {
    /// Text in this colour on a card.
    case onCard
    /// White text on this colour.
    case whiteOn
    /// Text in `ink` on this colour's tint (14 % light, 22 % dark) over a card.
    case inkOnTint(NinaHex)
    /// Text in this colour on `forest`.
    case onForest
    /// Decorative or a surface: no number.
    case none
}

/// A colour token: the live colour, its name, light / dark hex (and Increase Contrast), and the
/// contrast of its use in the current appearance.
struct GallerySwatch: View {
    let name: String
    let hex: NinaHex
    let color: Color
    let check: GalleryCheck

    @Environment(\.colorScheme) private var colorScheme

    init(_ name: String, hex: NinaHex, color: Color, check: GalleryCheck = .onCard) {
        self.name = name
        self.hex = hex
        self.color = color
        self.check = check
    }

    private var isDark: Bool { colorScheme == .dark }
    private var card: UInt32 { isDark ? NinaPalette.card.dark : NinaPalette.card.light }
    private var value: UInt32 { hex.resolved(dark: isDark, highContrast: false).hex }

    private var ratio: Double? {
        switch check {
        case .onCard:
            return NinaContrast.ratio(value, card)
        case .whiteOn:
            return NinaContrast.ratio(0xFFFFFF, value) // design-lint: allow white, measured against the swatch
        case .inkOnTint(let ink):
            let tint = NinaContrast.over(value, alpha: isDark ? 0.22 : 0.14, on: card)
            return NinaContrast.ratio(ink.resolved(dark: isDark, highContrast: false).hex, tint)
        case .onForest:
            return NinaContrast.ratio(value, NinaPalette.forest.light)
        case .none:
            return nil
        }
    }

    private var hexLine: String {
        var line = NinaHex.text(hex.light) + " / " + NinaHex.text(hex.dark)
        if hex.lightAlpha < 1 || hex.darkAlpha < 1 {
            line += " · \(Int((hex.lightAlpha * 100).rounded())) / \(Int((hex.darkAlpha * 100).rounded())) %"
        }
        if let lightHC = hex.lightHC, let darkHC = hex.darkHC {
            line += " · HC " + NinaHex.text(lightHC) + " / " + NinaHex.text(darkHC)
        }
        return line
    }

    var body: some View {
        HStack(spacing: NinaSpace.m - 2) {
            RoundedRectangle(cornerRadius: NinaRadius.tile, style: .continuous)
                .fill(color)
                .overlay {
                    RoundedRectangle(cornerRadius: NinaRadius.tile, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                }
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                Text(hexLine)
                    .font(NinaFont.micro.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: NinaSpace.xs)
            if let ratio {
                Text(NinaContrast.text(ratio))
                    .font(NinaFont.metricXS)
                    .foregroundStyle(ratio >= 4.5 ? NinaColor.accentInk : NinaColor.outsideInk)
            }
        }
    }
}

// MARK: - Colours

struct GalleryColors: View {
    var body: some View {
        GalleryCard("Brand", spacing: NinaSpace.s) {
            GallerySwatch("accent · text on card", hex: NinaPalette.accent, color: NinaColor.accent)
            GallerySwatch("accentInk · on its tint", hex: NinaPalette.accentInk, color: NinaColor.accentInk,
                          check: .inkOnTint(NinaPalette.accentInk))
            GallerySwatch("actionFill · white label", hex: NinaPalette.actionFill, color: NinaColor.actionFill, check: .whiteOn)
            GallerySwatch("forest · white text", hex: NinaPalette.forest, color: NinaColor.forest, check: .whiteOn)
            GallerySwatch("lime · on forest", hex: NinaPalette.lime, color: NinaColor.lime, check: .onForest)
            GalleryRingSwatch()
            GallerySwatch("ringTrack", hex: NinaPalette.ringTrack, color: NinaColor.ringTrack, check: .none)
            GallerySwatch("planned", hex: NinaPalette.planned, color: NinaColor.planned, check: .none)
        }
        GalleryCard("Surfaces and tiles", spacing: NinaSpace.s) {
            GallerySwatch("screen", hex: NinaPalette.screen, color: NinaColor.screen, check: .none)
            GallerySwatch("card", hex: NinaPalette.card, color: NinaColor.card, check: .none)
            GallerySwatch("inner", hex: NinaPalette.inner, color: NinaColor.inner, check: .none)
            // Round 9: the log field's placeholder (the Mac uses the system's).
            GallerySwatch("placeholder · empty field", hex: NinaPalette.placeholder, color: NinaColor.placeholder)
            HStack(spacing: NinaSpace.l) {
                ForEach(NinaTileHue.allCases) { (hue: NinaTileHue) in
                    VStack(spacing: NinaSpace.xs) {
                        NinaIconTile(GalleryColors.symbol(hue), hue: hue)
                        GalleryCaption(hue.rawValue)
                    }
                }
            }
        }
        GalleryFoodTiles()
    }

    static func symbol(_ hue: NinaTileHue) -> String {
        switch hue {
        case .food: "fork.knife"
        case .water: "drop.fill"
        case .body: "scalemass.fill"
        case .app: "gearshape.fill"
        }
    }
}

/// Round 7: the food tiles (`NinaColor.foodTile`, NinaCore `FoodTint`) – each with a food that
/// gets it – and a favourite badge with its star.
private struct GalleryFoodTiles: View {
    var body: some View {
        GalleryCard("Food tiles · favourite ★", spacing: NinaSpace.s) {
            NinaFlow(spacing: NinaSpace.s, lineSpacing: NinaSpace.s) {
                ForEach(FoodTint.allCases) { (tint: FoodTint) in
                    VStack(spacing: NinaSpace.xxs) {
                        CategoryBadge(category: .other, emoji: tint.sample, size: 34)
                        GalleryCaption(tint.rawValue)
                    }
                }
            }
            HStack(spacing: NinaSpace.m) {
                FoodBadge(record: GalleryFoodTiles.favorite, size: NinaBadge.row)
                Image(systemName: "star.fill")
                    .foregroundStyle(NinaColor.favorite)
                    .accessibilityHidden(true)
                GalleryCaption("favorite · " + NinaHex.text(NinaPalette.favorite.light) + " / " + NinaHex.text(NinaPalette.favorite.dark))
            }
        }
    }

    /// Made up: a favourite banana.
    static let favorite = FoodRecord(ref: FoodRef("gallery:banana"), name: "Banana", category: .fruit,
                                     nutrients: .zero, isFavorite: true)
}

/// The ring's gradient as a bar, with both ends' values.
private struct GalleryRingSwatch: View {
    var body: some View {
        HStack(spacing: NinaSpace.m - 2) {
            LinearGradient(colors: NinaColor.ringColors, startPoint: .leading, endPoint: .trailing)
                .frame(width: 34, height: 34)
                .clipShape(.rect(cornerRadius: NinaRadius.tile, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("ringStart → ringEnd")
                    .font(.subheadline.weight(.semibold))
                Text(NinaHex.text(NinaPalette.ringStart.light) + " → " + NinaHex.text(NinaPalette.ringEnd.light)
                     + " / " + NinaHex.text(NinaPalette.ringStart.dark) + " → " + NinaHex.text(NinaPalette.ringEnd.dark))
                    .font(NinaFont.micro.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - States

/// A nutrient's fill and ink, for the swatches and the tinted pills.
struct GalleryNutrientItem: Identifiable {
    let nutrient: Nutrient
    let fill: NinaHex
    let ink: NinaHex
    var id: String { nutrient.rawValue }

    var name: String { nutrient == .sodium ? "Salt" : nutrient.shortTitle }

    static let all: [GalleryNutrientItem] = [
        GalleryNutrientItem(nutrient: .protein, fill: NinaPalette.protein, ink: NinaPalette.proteinInk),
        GalleryNutrientItem(nutrient: .carbs, fill: NinaPalette.carbs, ink: NinaPalette.carbsInk),
        GalleryNutrientItem(nutrient: .fat, fill: NinaPalette.fat, ink: NinaPalette.fatInk),
        GalleryNutrientItem(nutrient: .fiber, fill: NinaPalette.fiber, ink: NinaPalette.fiberInk),
        GalleryNutrientItem(nutrient: .sugar, fill: NinaPalette.sugar, ink: NinaPalette.sugarInk),
        GalleryNutrientItem(nutrient: .saturatedFat, fill: NinaPalette.saturatedFat, ink: NinaPalette.saturatedFatInk),
        GalleryNutrientItem(nutrient: .sodium, fill: NinaPalette.salt, ink: NinaPalette.saltInk),
        GalleryNutrientItem(nutrient: .water, fill: NinaPalette.water, ink: NinaPalette.waterInk),
    ]
}

struct GalleryStates: View {
    var body: some View {
        GalleryCard("States · fill, ink on the tint, StatusPill", spacing: NinaSpace.s) {
            GallerySwatch("onTrack", hex: NinaPalette.accent, color: NinaTone.onTrack.fill, check: .inkOnTint(NinaPalette.accentInk))
            GallerySwatch("outside", hex: NinaPalette.outside, color: NinaTone.outside.fill, check: .inkOnTint(NinaPalette.outsideInk))
            GallerySwatch("under", hex: NinaPalette.under, color: NinaTone.under.fill, check: .inkOnTint(NinaPalette.underInk))
            GallerySwatch("alert", hex: NinaPalette.alert, color: NinaTone.alert.fill, check: .inkOnTint(NinaPalette.alertInk))
            GallerySwatch("body", hex: NinaPalette.body, color: NinaTone.body.fill, check: .inkOnTint(NinaPalette.bodyInk))
            NinaFlow {
                StatusPill(tone: .onTrack, text: "On track")
                StatusPill(tone: .outside, text: "Slower than planned", symbol: "tortoise.fill")
                StatusPill(tone: .outside, text: "Faster than planned", symbol: "hare.fill")
                StatusPill(tone: .under, text: "Under")
                StatusPill(tone: .body, text: "Current · week 4 of 15", symbol: PhaseTimeline.currentSymbol)
                StatusPill(tone: .neutral, text: "Learning your trend")
                StatusPill(tone: .alert, text: "Not saved")
            }
        }
        GalleryCard("Nutrient tints · ink on the tint") {
            NinaFlow {
                ForEach(GalleryNutrientItem.all) { (item: GalleryNutrientItem) in
                    Text(item.name + " 42 g")
                        .font(NinaFont.metricXS)
                        .foregroundStyle(NutrientStyle.ink(item.nutrient))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .ninaTinted(NutrientStyle.color(item.nutrient), in: Capsule())
                }
            }
        }
    }
}

// MARK: - Nutrients

struct GalleryNutrients: View {
    var body: some View {
        GalleryCard("Nutrients · fill, and ink on its tint", spacing: NinaSpace.s) {
            GallerySwatch("energy (accent)", hex: NinaPalette.accent, color: NutrientStyle.color(.energy),
                          check: .inkOnTint(NinaPalette.accentInk))
            ForEach(GalleryNutrientItem.all) { (item: GalleryNutrientItem) in
                GallerySwatch(item.name.lowercased(), hex: item.fill, color: NutrientStyle.color(item.nutrient),
                              check: .inkOnTint(item.ink))
            }
            GallerySwatch("alcohol · caffeine (kept)", hex: NinaPalette.alcohol, color: NinaColor.alcohol, check: .none)
        }
    }
}

// MARK: - Type

struct GalleryType: View {
    var body: some View {
        GalleryCard("Numbers · SF Pro Rounded, monospaced digits", spacing: NinaSpace.s) {
            sample("hero 44 ↕") { Text("1,140").ninaHeroFont() }
            sample("entry 52 ↕") { Text("67.3").ninaEntryFont() }
            sample("metricL 28") { MetricText(value: "67.1", unit: "kg") }
            sample("metricM 20") { MetricText(value: "1,260", unit: "kcal", font: NinaFont.metricM) }
            sample("metricS 17") { MetricText(value: "96", unit: "/125 g", font: NinaFont.metricS) }
            sample("metricXS 15") { Text("P 34 · C 0 · F 19").font(NinaFont.metricXS) }
        }
        GalleryCard("Words · SF Pro", spacing: NinaSpace.s) {
            sample("cardTitle 17") { Text("Breakfast").font(NinaFont.cardTitle) }
            sample("row 17") { Text("Greek yoghurt").font(NinaFont.row) }
            sample("rowDetail 15") { Text("150 g · planned 18:30").font(NinaFont.rowDetail).foregroundStyle(.secondary) }
            sample("pill 15") { Text("Creatine").font(NinaFont.pill) }
            sample("label 13") { Text("Eaten").font(NinaFont.label).foregroundStyle(.secondary) }
            sample("unit 13") { Text("kcal").font(NinaFont.unit).foregroundStyle(.secondary) }
            sample("note 13") { Text("This day stays out of your check-in.").font(NinaFont.note).foregroundStyle(.secondary) }
            sample("micro 11") { Text("M  T  W  T  F  S  S").font(NinaFont.micro) }
        }
    }

    /// The token's name, then the sample on the same baseline.
    private func sample<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            GalleryCaption(name)
                .frame(width: 84, alignment: .leading)
            content()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Layout

struct GalleryLayout: View {
    private struct Space: Identifiable {
        let name: String
        let value: CGFloat
        var id: String { name }
    }

    private let spaces: [Space] = [
        Space(name: "xxs", value: NinaSpace.xxs), Space(name: "xs", value: NinaSpace.xs), Space(name: "s", value: NinaSpace.s),
        Space(name: "m", value: NinaSpace.m), Space(name: "l", value: NinaSpace.l), Space(name: "xl", value: NinaSpace.xl),
        Space(name: "xxl", value: NinaSpace.xxl), Space(name: "xxxl", value: NinaSpace.xxxl), Space(name: "huge", value: NinaSpace.huge),
    ]
    private let symbols = ["fork.knife", "bolt.fill", "drop.fill", "scalemass.fill", "ruler", "percent",
                           "camera", "checklist", "flag.pattern.checkered"]

    var body: some View {
        GalleryCard("Spacing · 4-pt grid") {
            HStack(alignment: .bottom, spacing: NinaSpace.s) {
                ForEach(spaces) { (space: Space) in
                    VStack(spacing: NinaSpace.xs) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(NinaColor.accent.opacity(0.6))
                            .frame(width: 14, height: space.value)
                        GalleryCaption(space.name)
                    }
                }
            }
        }
        GalleryCard("Radii · concentric") {
            HStack(alignment: .top, spacing: NinaSpace.m) {
                radius("card \(Int(NinaRadius.card))", NinaRadius.card, size: 64)
                radius("inner \(Int(NinaRadius.inner))", NinaRadius.inner, size: 48)
                radius("tile \(Int(NinaRadius.tile))", NinaRadius.tile, size: 30)
                radius("badge 36", NinaRadius.badge(36), size: 36)
                VStack(spacing: NinaSpace.xs) {
                    Capsule().fill(NinaColor.inner).frame(width: 56, height: 28)
                    GalleryCaption("capsule")
                }
            }
        }
        GalleryCard("Elevation · drag lift") {
            HStack(spacing: NinaSpace.l) {
                Text("Inner").font(NinaFont.rowDetail).ninaInner()
                Text("Dragged").font(NinaFont.rowDetail).ninaInner().ninaDragLift(true)
            }
        }
        GalleryCard("Symbols · one per concept") {
            HStack(spacing: NinaSpace.m) {
                ForEach(symbols, id: \.self) { (symbol: String) in
                    Image(systemName: symbol)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(NinaColor.accent)
                        .frame(width: 24)
                }
            }
        }
        GalleryCard("Motion and haptics") {
            Text("snappy 0.3 s · settle spring 0.45 s · fill 0.6 s · calm 0.2 s (Reduce Motion) · celebrate 1 s")
                .font(NinaFont.note)
                .fixedSize(horizontal: false, vertical: true)
            Text("success · selection · increase / decrease · water (light impact) · undo (soft) · warning")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func radius(_ name: String, _ radius: CGFloat, size: CGFloat) -> some View {
        VStack(spacing: NinaSpace.xs) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(NinaColor.inner)
                .frame(width: size, height: size)
            GalleryCaption(name)
        }
    }
}

// MARK: - Pills

struct GalleryPills: View {
    @State private var scope = "All"
    @State private var foodsPage = FoodsPage.foods
    @State private var progressPage = ProgressPage.body

    var body: some View {
        GalleryCard("NinaPageTabs · iPhone pages (a menu at AX sizes)") {
            NinaPageTabs(selection: $foodsPage, pages: FoodsPage.allCases, title: { (page: FoodsPage) -> String in page.title })
            NinaPageTabs(selection: $progressPage, pages: ProgressPage.allCases, title: { (page: ProgressPage) -> String in page.title })
        }
        GalleryCard("DayTypeChip · manual, schedule, suggested") {
            NinaFlow {
                DayTypeChip(emoji: "🎾", title: "Tennis", quota: "2 of 2 this week", state: .manual)
                DayTypeChip(emoji: "🏋️", title: "Gym", state: .schedule)
                DayTypeChip(emoji: "🎾", title: "Make it a tennis day?", state: .suggested, showsChevron: false)
            }
        }
        GalleryCard("CheckPill · open, body, overdue, done, skipped, flash") {
            NinaFlow {
                CheckPill(title: "Creatine", emoji: "💊")
                CheckPill(title: "Weigh in", symbol: "scalemass.fill", tone: .body)
                CheckPill(title: "Narrow waist", symbol: "ruler", detail: "overdue 3 days", tone: .body)
                CheckPill(title: "Creatine", emoji: "💊", state: .done)
                CheckPill(title: "Stretch", emoji: "🧘", state: .skipped)
                CheckPill(title: "Weigh in", state: .flash("74.2 · avg 74.6"))
                AllDonePill(celebrates: false)
            }
        }
        GalleryCard("ProteinPill · plain, with P, ✓ reached, planned reach (dashed) · FilterChip · Chip (kept)") {
            NinaFlow {
                ProteinPill(grams: 18, goal: 25)
                ProteinPill(grams: 40, goal: 25)
                // Round 9: a meal's pill in its header (`TodayCoachProteinPill`, TodayCoachViews.swift).
                ProteinPill(grams: 12, goal: 35, prefix: "P")
                ProteinPill(grams: 31, goal: 25, prefix: "P", reached: true)
                // Planned food would reach the minimum: the dashed outline.
                ProteinPill(grams: 18, goal: 25, prefix: "P")
                    .overlay {
                        Capsule()
                            .strokeBorder(NinaColor.protein.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    }
            }
            NinaFlow {
                ForEach(["All", "Favorites", "Recent", "Mine", "Meals"], id: \.self) { (name: String) in
                    FilterChip(name, count: name == "Recent" ? 12 : nil, isOn: scope == name) { scope = name }
                }
            }
            NinaFlow {
                Chip(text: "High protein", tint: NinaColor.protein)
                Chip(text: "Light", tint: NinaColor.accent)
                Chip(text: "#breakfast", tint: NinaColor.accent, isSelected: true)
                CategoryBadge(category: .fruit, emoji: "🍌", size: 36)
                CategoryBadge(category: .fruit, emoji: "🍌", size: 54)
            }
        }
    }
}

// MARK: - Buttons

struct GalleryButtons: View {
    @State private var steps = 3

    var body: some View {
        GalleryCard("Primary · default, disabled, working") {
            Button {} label: { NinaButtonLabel("Add · 248 kcal", symbol: "plus").frame(maxWidth: .infinity) }
                .ninaPrimaryAction()
            Button {} label: { NinaButtonLabel("Log · 456 kcal", symbol: "checkmark").frame(maxWidth: .infinity) }
                .ninaPrimaryAction()
                .disabled(true)
            // As SheetActionBar draws it: a working button is disabled, so its spinner shows on the grey fill.
            Button {} label: { NinaButtonLabel("Saving", symbol: "checkmark", isWorking: true).frame(maxWidth: .infinity) }
                .ninaPrimaryAction()
                .disabled(true)
        }
        GalleryCard("Secondary · card action · link · destructive") {
            NinaFlow(spacing: NinaSpace.m) {
                Button("Skip") {}.ninaSecondaryAction()
                Button("Measure") {}.ninaCardAction()
                Button("Same as Last Time") {}.ninaLink()
                // The app's accent tint would override the role: the alert's ink, as text on its own tint.
                Button("Delete", role: .destructive) {}.buttonStyle(.bordered).tint(NinaColor.alertInk)
            }
        }
        GalleryCard("Icon · row add · − / +") {
            HStack(spacing: NinaSpace.s) {
                InfoButton("Planned", "Food you planned for later today. It counts once you mark it eaten.")
                NinaIconButton("Add Water", symbol: "drop.fill", tint: NinaColor.water) {}
                NinaIconButton("Favorite", symbol: "star") {}
                RowAddButton("Log Banana") {}
                Spacer(minLength: 0)
                NinaStepButton(.decrease, label: "Minus 1") { steps -= 1 }
                Text("\(steps)")
                    .font(NinaFont.metricS)
                    .contentTransition(.numericText(value: Double(steps)))
                NinaStepButton(.increase, label: "Plus 1") { steps += 1 }
            }
            .ninaAnimation(NinaMotion.snappy, value: steps)
            // The ⊕ for the second after a tap.
            HStack(spacing: NinaSpace.s) {
                RowAddSymbol(confirmed: true)
                Text("Logged – the ⊕ shows ✓ for a second")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            // Round 9: the ⊕ that grows with the text size (up to 1.6 ×).
            HStack(spacing: NinaSpace.s) {
                RowAddSymbol(confirmed: false, scales: true)
                Text("Scales – grows with the text size, up to 1.6 ×")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
        GalleryCard("SheetActionBar · iPhone glass bar, Mac footer") {
            SheetActionBar(primary: SheetAction("Next: Waist", symbol: "chevron.right") {},
                           secondary: SheetAction("Back") {},
                           cancel: SheetAction("Cancel") {})
                .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        }
    }
}
