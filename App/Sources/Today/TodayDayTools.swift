import SwiftUI
import BinisoftKit
import NinaCore

/// The day tools at the end of Today (§5.3): up to three buttons – Nutrients (all nutrients of
/// the day), Copy & Plan (copy to today, plan tomorrow like this, another day, save the day as a
/// meal) and Checks (a past day's daily checks, a tap ticks one with Undo). `.tiles` (the iPad and
/// Mac day column): a card of equal tiles and, with a plan, the "Not Everything Is Logged" switch
/// (the day stays out of the check-in). `.row` (the day's footer on iPhone, round 7): three small
/// 44 pt buttons in a row, no card; the switch is in ⋯ and in Nutrients of the Day. The buttons
/// stack at the accessibility sizes.
struct TodayDayTools: View {
    enum Style: Sendable { case tiles, row }

    let day: DayKey
    let entries: [LogEntry]
    /// A past day's checks (empty on today and later days).
    let dayChecks: [TodayCoachDayCheck]
    /// The switch shows (a set-up plan, today or earlier, something logged or already marked).
    let showsIncompleteLog: Bool
    @Binding var isIncompleteLog: Bool
    var style: Style = .tiles

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    @ViewBuilder
    var body: some View {
        if style == .row {
            row
        } else {
            tilesCard
        }
    }

    /// Three small buttons, side by side, each name whole and at full size: the chips share the
    /// row's width but never go below their content, with less padding where the usual doesn't fit
    /// ("Nutrients | Copy & Plan | Checks" on a narrow iPhone), stacked where even that doesn't fit
    /// and at the accessibility sizes. (`ViewThatFits` takes the first row whose content fits; the
    /// chips' shared widths come after that.)
    @ViewBuilder
    private var row: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                rowButtons(padding: NinaSpace.m, wraps: true)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.s) {
                    rowButtons(padding: NinaSpace.m)
                }
                HStack(spacing: NinaSpace.s) {
                    rowButtons(padding: NinaSpace.s)
                }
                VStack(alignment: .leading, spacing: NinaSpace.s) {
                    rowButtons(padding: NinaSpace.m, wraps: true)
                }
            }
        }
    }

    /// The row's chips with `padding` on either side of each chip's content; `wraps` where they
    /// are stacked (a name may take two lines there instead of running past the card).
    @ViewBuilder
    private func rowButtons(padding: CGFloat, wraps: Bool = false) -> some View {
        Button {
            app.sheet = .dayNutrition(day)
        } label: {
            TodayDayToolChip(title: "Nutrients", symbol: "list.bullet.rectangle", padding: padding, wraps: wraps)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("All nutrients of the day")
        if !entries.isEmpty {
            Menu {
                dayActions
            } label: {
                TodayDayToolChip(title: "Copy & Plan", symbol: "doc.on.doc", padding: padding, wraps: wraps)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Copy or plan this day")
        }
        if !dayChecks.isEmpty {
            Menu {
                pastChecks
            } label: {
                TodayDayToolChip(title: "Checks", symbol: "checklist", padding: padding, wraps: wraps)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Checks of this day")
        }
    }

    private var tilesCard: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            tools
            if showsIncompleteLog {
                Divider()
                incompleteLogRow
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
    }

    @ViewBuilder
    private var tools: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                toolButtons
            }
        } else {
            HStack(alignment: .top, spacing: NinaSpace.s) {
                toolButtons
            }
        }
    }

    @ViewBuilder
    private var toolButtons: some View {
        Button {
            app.sheet = .dayNutrition(day)
        } label: {
            TodayDayToolLabel(title: "Nutrients", symbol: "list.bullet.rectangle", isStacked: typeSize.isAccessibilitySize)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("All nutrients of the day")
        if !entries.isEmpty {
            Menu {
                dayActions
            } label: {
                TodayDayToolLabel(title: "Copy & Plan", symbol: "doc.on.doc", isStacked: typeSize.isAccessibilitySize)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Copy or plan this day")
        }
        if !dayChecks.isEmpty {
            Menu {
                pastChecks
            } label: {
                TodayDayToolLabel(title: "Checks", symbol: "checklist", isStacked: typeSize.isAccessibilitySize)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Checks of this day")
        }
    }

    /// "Not Everything Is Logged": the day stays out of check-ins and adherence.
    private var incompleteLogRow: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Toggle(isOn: $isIncompleteLog) {
                Label("Not Everything Is Logged", systemImage: "exclamationmark.circle")
            }
            .tint(NinaColor.actionFill)
            // A switch on the Mac too (a List there drew a pale checkbox).
            .toggleStyle(.switch)
            Text("This day stays out of your check-in.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var dayActions: some View {
        Button("Copy to Today", systemImage: "doc.on.doc") { app.copy(entries.filter(\.isEaten), to: app.today) }
            .disabled(day == app.today || !entries.contains(where: \.isEaten))
        Button("Plan Tomorrow Like This", systemImage: "calendar.badge.plus") {
            app.copy(entries.filter { $0.entryStatus != .skipped }, to: app.today.adding(days: 1), status: .planned)
        }
        Button("Copy to Another Day…", systemImage: "calendar") { app.todayOpenDaySheet(entries, move: false) }
        // Eaten food only (planned food when nothing is eaten yet, never skipped food): SaveAsMealView.
        Button("Save Day as Meal…", systemImage: "square.and.arrow.down.on.square") { app.sheet = .saveAsMeal(entries) }
            .disabled(!entries.contains { $0.entryStatus != .skipped })
    }

    /// A past day's daily checks: a tap marks one done (or open again), with Undo.
    @ViewBuilder
    private var pastChecks: some View {
        ForEach(dayChecks) { (check: TodayCoachDayCheck) in
            Button {
                _ = app.toggleCheck(check.id, on: day)
            } label: {
                Label(check.title, systemImage: check.symbol)
            }
        }
    }
}

/// A small day tool in the footer's row: the symbol and its name in an inner capsule, 44 pt high.
/// In a row the name is never cut or shrunk (the chip is at least as wide as it); spare width is
/// shared. Stacked (`wraps`), the name may take two lines, so the chip stays inside the card.
private struct TodayDayToolChip: View {
    let title: String
    let symbol: String
    /// On either side of the symbol and name: `m`, or `s` where the row is tight.
    var padding: CGFloat = NinaSpace.m
    /// Stacked: the name wraps to the width it gets instead of keeping its whole width.
    var wraps = false

    var body: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(NinaColor.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(wraps ? 2 : 1)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: !wraps, vertical: wraps)
        }
        .padding(.horizontal, padding)
        .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget)
        .background(NinaColor.inner, in: .capsule)
        .contentShape(.capsule)
    }
}

/// A day tool: the symbol over its name in an inner tile (side by side in a row when stacked).
private struct TodayDayToolLabel: View {
    let title: String
    let symbol: String
    let isStacked: Bool

    var body: some View {
        Group {
            if isStacked {
                HStack(spacing: NinaSpace.m) {
                    icon
                    name
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, NinaSpace.m)
            } else {
                VStack(spacing: NinaSpace.xs + 2) {
                    icon
                    name
                }
                .padding(.horizontal, NinaSpace.xs)
            }
        }
        .frame(maxWidth: .infinity, minHeight: isStacked ? 52 : 68)
        .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .contentShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.title3)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(NinaColor.accent)
            .accessibilityHidden(true)
    }

    private var name: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
    }
}
