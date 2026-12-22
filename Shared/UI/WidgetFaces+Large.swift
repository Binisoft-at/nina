import SwiftUI
import NinaCore
#if os(iOS) || os(watchOS)
import WidgetKit
#endif

// "Your day" – the large Today widget (round 7, iPhone and iPad Home Screen): the day type and
// the date, the calorie ring with planned food as beads and eaten / goal / planned next to it,
// four priorities, the day's meals (each with its kcal, its planned food to confirm with ✓, its
// usual to log with ⊕, or + to open Log Food there), and water with − and + and the next open
// check. Right after a food is logged here, the last line offers Undo for two minutes.

struct TodayLargeFace: View {
    let snapshot: TodaySnapshot
    let mode: WidgetFaceMode
    /// The surface behind (forest); nil where the system draws none.
    let surface: Color?
    let nextCheck: CoachSnapshot.Check?
    let undo: WidgetUndoOffer?
    let date: Date

    private var text: TodayFaceText { TodayFaceText(snapshot: snapshot) }
    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    // The large widget's content area is about 330 × 350 pt: header 20, ring 88 (with 4 above and
    // below: its stroke reaches past its frame, clear of the day-type pill and the meters), meters
    // 41, four meal rows of 32, the bottom line 36 and five gaps of 4 leave a little room for
    // larger text.
    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            header
            HStack(alignment: .center, spacing: NinaSpace.l) {
                TodayFaceRing(text: text, mode: mode, diameter: 88, surface: surface, showsPlanned: true)
                    .padding(.vertical, NinaSpace.xs)
                numbers
            }
            meters
            meals
            Spacer(minLength: 0)
            bottom
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Parts

    /// "🏋️ Gym" and the date.
    private var header: some View {
        HStack(spacing: NinaSpace.s) {
            if let name = snapshot.dayTypeName, !name.isEmpty {
                HStack(spacing: NinaSpace.xs) {
                    if mode.isFullColor, let emoji = text.emoji {
                        Text(emoji)
                    } else if let symbol = text.daySymbol {
                        Image(systemName: symbol)
                    }
                    Text(name)
                        .lineLimit(1)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                .padding(.horizontal, NinaSpace.s)
                .padding(.vertical, NinaSpace.xxs)
                .background(mode.isFullColor ? ForestStyle.fill : Color.primary.opacity(0.12), in: .capsule)
                .faceAccentable()
            } else {
                Text("Today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
            }
            Spacer(minLength: 0)
            Text(date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                .font(.caption.weight(.medium))
                .foregroundStyle(secondary)
                .lineLimit(1)
        }
    }

    /// Eaten, goal and planned kcal.
    private var numbers: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            stat("Eaten", Fmt.energy(snapshot.energy))
            stat("Goal", Fmt.energy(snapshot.energyGoal))
            if let planned = snapshot.plannedEnergy, planned > 0 {
                stat("Planned", Fmt.energy(planned))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(secondary)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(NinaFont.metricS)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .faceInvalidatable()
        }
        .accessibilityElement(children: .combine)
    }

    private var meters: some View {
        HStack(alignment: .top, spacing: NinaSpace.s) {
            ForEach(text.meters(limit: 4)) { (meter: MacroMeter) in
                WidgetMeterColumn(meter: meter, mode: mode)
            }
        }
    }

    private var meals: some View {
        VStack(spacing: 0) {
            ForEach(snapshot.mealRows(limit: 4)) { (row: TodaySnapshot.MealRow) in
                TodayLargeMealRow(row: row, mode: mode)
            }
        }
    }

    /// Undo while it lasts; else water with − and +, and the next open check.
    @ViewBuilder
    private var bottom: some View {
        if let undo, date < undo.until {
            TodayActionCapsule(capsule: .undo(undo), snapshot: snapshot, mode: mode)
        } else {
            HStack(spacing: NinaSpace.s) {
                water
                if let nextCheck {
                    WidgetCheckToggle(check: nextCheck, mode: mode)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var water: some View {
        let words = WaterFaceText(snapshot: snapshot)
        return HStack(spacing: NinaSpace.xs) {
            Image(systemName: "drop.fill")
                .foregroundStyle(mode.isFullColor ? NinaColor.water : Color.primary)
            Text(Fmt.volume(snapshot.water))
                .font(.system(.footnote, design: .rounded, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(value: snapshot.water))
                .faceInvalidatable()
                .accessibilityLabel(words.spoken)
            WidgetActionButton(.removeWater) {
                roundIcon("minus.circle")
            }
            .accessibilityLabel("Remove the last glass")
            WidgetActionButton(.addWater) {
                roundIcon("plus.circle.fill")
            }
            .accessibilityLabel(words.addSpoken)
        }
    }

    private func roundIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(mode.isFullColor ? NinaColor.water : Color.primary)
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
    }
}

/// One meal of the large face: its emoji and name, then what one tap does there.
private struct TodayLargeMealRow: View {
    let row: TodaySnapshot.MealRow
    let mode: WidgetFaceMode

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }
    private var line: TodaySnapshot.MealLine { row.line }

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            Link(destination: WidgetFace.ninaURL(NinaLink.add(meal: row.slot.id, day: nil, text: nil))) {
                HStack(spacing: NinaSpace.xs + 2) {
                    if mode.isFullColor {
                        Text(row.slot.emoji)
                            .font(.footnote)
                            .frame(width: 20)
                    }
                    Text(row.slot.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Spacer(minLength: NinaSpace.xs)
                    detail
                }
            }
            .accessibilityElement(children: .combine)
            trailing
        }
        .frame(minHeight: 32)
    }

    /// "456 kcal", "planned 620", the usual's name.
    @ViewBuilder
    private var detail: some View {
        if line.eaten > 0 {
            Text(Fmt.energy(line.eaten))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .faceInvalidatable()
        } else if line.planned > 0 {
            // The forest's secondary text: the planned bead colour is too dark to read on forest.
            Text("planned \(Fmt.number(line.planned.rounded(), decimals: 0))")
                .font(.caption2.weight(.medium))
                .foregroundStyle(secondary)
                .lineLimit(1)
        } else if let usual = line.usual {
            Text(usual.name)
                .font(.caption2)
                .foregroundStyle(secondary)
                .lineLimit(1)
        } else if line.isLogged {
            Text("Skipped")
                .font(.caption2)
                .foregroundStyle(secondary)
        }
    }

    /// ✓ planned food eaten, ⊕ the usual, + Log Food there – or nothing once eaten.
    @ViewBuilder
    private var trailing: some View {
        if line.planned > 0 {
            WidgetActionButton(.eatPlanned(id: nil, meal: row.slot.id, name: row.slot.name, energy: line.planned)) {
                WidgetRoundGlyph(symbol: "checkmark", mode: mode, target: 32)
            }
            .accessibilityLabel("\(row.slot.name): eaten as planned, \(Fmt.number(line.planned.rounded(), decimals: 0)) kilocalories")
        } else if line.eaten <= 0, !line.isLogged, let usual = line.usual {
            WidgetActionButton(.logItem(usual, meal: row.slot.id)) {
                WidgetRoundGlyph(symbol: "plus", mode: mode, target: 32)
            }
            .accessibilityLabel("Log \(usual.name) to \(row.slot.name), \(Fmt.number(usual.energy.rounded(), decimals: 0)) kilocalories")
        } else if line.eaten <= 0, !line.isLogged {
            Link(destination: WidgetFace.ninaURL(NinaLink.add(meal: row.slot.id, day: nil, text: nil))) {
                Image(systemName: "plus.circle")
                    .font(.title3)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Log \(row.slot.name)")
        } else {
            Color.clear
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
        }
    }
}
