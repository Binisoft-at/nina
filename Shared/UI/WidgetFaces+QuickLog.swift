import SwiftUI
import NinaCore

// The Quick Log widget's faces (round 7): favourites, saved meals and the foods logged most, as
// tiles that log with one tap into the meal of the hour (on the iPhone without opening Nina –
// `NinaWidgetLogItemIntent`, the app writes it with Undo). A food not eaten in the last four
// weeks has no amount to repeat: its tile opens Nina at the food. Lists come from NinaCore
// `QuickLogList` (`<group>/Nina/quick-items.json`).

/// The Quick Log widget.
struct QuickLogFace: View {
    /// The tiles, in order (the person's picks, else the list's first ones).
    let items: [QuickLogList.Item]
    /// The meal a tap logs to (the meal of the hour); nil: Nina asks.
    let meal: MealSlot?
    let family: WidgetFaceFamily
    var mode: WidgetFaceMode = .fullColor
    /// Undo for a food just logged from a widget, while it lasts.
    var undo: WidgetUndoOffer? = nil
    /// The app hasn't written the list yet.
    var isEmpty: Bool = false

    init(items: [QuickLogList.Item], meal: MealSlot?, family: WidgetFaceFamily, mode: WidgetFaceMode = .fullColor,
         undo: WidgetUndoOffer? = nil, isEmpty: Bool = false) {
        self.items = items
        self.meal = meal
        self.family = family
        self.mode = mode
        self.undo = undo
        self.isEmpty = isEmpty
    }

    /// Tiles a family has room for.
    static func capacity(_ family: WidgetFaceFamily) -> Int {
        switch family {
        case .small: 4
        case .medium: 4
        case .large: 8
        case .circular, .rectangular, .inline: 1
        }
    }

    var body: some View {
        content
            .faceSurface()
    }

    @ViewBuilder
    private var content: some View {
        if isEmpty || items.isEmpty {
            QuickLogEmptyFace(mode: mode, isEmpty: isEmpty)
        } else {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                QuickLogHeader(meal: meal, mode: mode, undo: family == .small ? nil : undo)
                QuickLogGrid(items: Array(items.prefix(QuickLogFace.capacity(family))), meal: meal, mode: mode,
                             showsDetail: family != .small, columns: 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// "Log to Lunch" and, while it lasts, Undo of the food just logged.
private struct QuickLogHeader: View {
    let meal: MealSlot?
    let mode: WidgetFaceMode
    let undo: WidgetUndoOffer?

    private var secondary: Color { mode.isFullColor ? ForestStyle.secondary : Color.secondary }

    var body: some View {
        HStack(spacing: NinaSpace.xs) {
            if let undo {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                Text(undo.text)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: NinaSpace.xs)
                WidgetActionButton(.undo(undo.actionID)) {
                    Text("Undo")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                        .frame(minWidth: 44, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Undo: \(undo.text)")
            } else {
                Text(title)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .lineLimit(1)
                    .faceAccentable()
                Spacer(minLength: 0)
            }
        }
        .font(.footnote.weight(.semibold))
    }

    private var title: String {
        guard let meal else { return "Quick log" }
        return mode.isFullColor ? "\(meal.emoji) \(meal.name)" : meal.name
    }
}

/// The tiles, two to a row.
private struct QuickLogGrid: View {
    let items: [QuickLogList.Item]
    let meal: MealSlot?
    let mode: WidgetFaceMode
    let showsDetail: Bool
    let columns: Int

    var body: some View {
        let rows = stride(from: 0, to: items.count, by: columns).map { (start: Int) -> [QuickLogList.Item] in
            Array(items[start..<min(start + columns, items.count)])
        }
        return VStack(spacing: NinaSpace.xs) {
            ForEach(0..<rows.count, id: \.self) { (index: Int) in
                HStack(spacing: NinaSpace.xs) {
                    ForEach(rows[index]) { (item: QuickLogList.Item) in
                        QuickLogTile(item: item, meal: meal, mode: mode, showsDetail: showsDetail)
                    }
                    if rows[index].count < columns {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

/// One tile: the emoji, the name, the kcal (and the amount) – a tap logs it, or opens Nina.
private struct QuickLogTile: View {
    let item: QuickLogList.Item
    let meal: MealSlot?
    let mode: WidgetFaceMode
    let showsDetail: Bool

    var body: some View {
        Group {
            if item.canLog, let meal {
                WidgetActionButton(.logItem(item.quickItem(meal: meal.id), meal: meal.id)) {
                    tile(symbol: "plus")
                }
                .accessibilityLabel("Log \(item.name)\(spokenDetail) to \(meal.name)")
            } else {
                Link(destination: WidgetFace.ninaURL(item.link(meal: meal?.id))) {
                    tile(symbol: "chevron.right")
                }
                .accessibilityLabel("\(item.name). Opens Nina at the food.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var spokenDetail: String {
        var parts: [String] = []
        if let amount = item.amount { parts.append(amount) }
        if let energy = item.energy { parts.append(Fmt.energy(energy)) }
        return parts.isEmpty ? "" : ", " + parts.joined(separator: ", ")
    }

    private var detail: String? {
        guard let energy = item.energy else { return "Open in Nina" }
        return Fmt.energy(energy)
    }

    /// Names longer than this ("Haferflocken mit Topfen und Beeren") drop the tile's emoji: two
    /// whole lines in a half-width tile need its width.
    static let longName = 22

    /// The emoji where it fits beside the name (full colour only).
    private var showsEmoji: Bool {
        mode.isFullColor && !item.emoji.isEmpty && item.name.count <= QuickLogTile.longName
    }

    private func tile(symbol: String) -> some View {
        HStack(spacing: NinaSpace.xs) {
            if showsEmoji {
                Text(item.emoji)
                    .font(.title3)
            }
            VStack(alignment: .leading, spacing: 0) {
                // Two lines where the tile has room, never shrunk: every name the same size (a long
                // one takes the emoji's place, `showsEmoji`).
                Text(item.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                if showsDetail, let detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showsDetail {
                Image(systemName: symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
            }
        }
        .padding(.horizontal, NinaSpace.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(mode.isFullColor ? ForestStyle.fill : Color.primary.opacity(0.12),
                    in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// Before the app wrote the list, or with nothing to offer yet.
private struct QuickLogEmptyFace: View {
    let mode: WidgetFaceMode
    let isEmpty: Bool

    var body: some View {
        Link(destination: WidgetFace.url("add")) {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Image(systemName: "star.circle.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                Text(isEmpty ? "Open Nina once to fill this in." : "Add foods to Favorites in Nina to log them here with one tap.")
                    .font(.caption)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                    .lineLimit(4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
