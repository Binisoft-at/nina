import SwiftUI

// Rows and numbers (round 6, §5.7). At the accessibility sizes a row's value moves under its
// title instead of squeezing it.
//
//     MetricText(value: "67.1", unit: "kg")                           // number + smaller secondary unit
//     MetricText(value: "1,140", unit: "kcal left", font: NinaFont.metricM, numericValue: 1140)
//     NinaRow(icon: .tile("drop.fill", .water), title: "Water", value: "1.25", unit: "l", accessory: .chevron)
//     NinaRow(icon: .emoji("🍌"), title: "Banana", subtitle: "1 medium · 118 g", accessory: .add("Log Banana", { log() }))
//     ValueRow(label: "Rate", value: "+0.11", unit: "kg a week", tone: .outside, status: "Slower than planned")
//     NinaFoodRow("Banana", detail: "Banane · 1 medium (118 g)", value: "105") { CategoryBadge(category: .fruit) }
//     NinaIconTile("drop.fill", hue: .water)

/// A number with its unit set smaller and secondary: "67.1 kg". `numericValue` makes the number
/// roll when it changes (`.numericText`). `tint` colours the number (default primary); `unitTint`
/// the unit – needed inside a tinted button, where `.secondary` turns into the tint at half
/// strength (an inline number's "kg" came out at 2.3 : 1).
struct MetricText: View {
    let value: String
    let unit: String?
    let font: Font
    let numericValue: Double?
    let tint: Color?
    let unitTint: Color?

    init(value: String, unit: String? = nil, font: Font = NinaFont.metricL, numericValue: Double? = nil,
         tint: Color? = nil, unitTint: Color? = nil) {
        self.value = value
        self.unit = unit
        self.font = font
        self.numericValue = numericValue
        self.tint = tint
        self.unitTint = unitTint
    }

    var body: some View {
        text
            .contentTransition(transition)
    }

    private var transition: ContentTransition {
        if let numericValue { return .numericText(value: numericValue) }
        return .identity
    }

    private var text: Text {
        let number = Text(value).font(font).foregroundStyle(tint ?? Color.primary)
        guard let unit, !unit.isEmpty else { return number }
        let unitStyle: AnyShapeStyle = unitTint.map { AnyShapeStyle($0) }
            ?? AnyShapeStyle(HierarchicalShapeStyle.secondary)
        let suffix = Text(" " + unit).font(NinaFont.unit).foregroundStyle(unitStyle)
        return Text("\(number)\(suffix)")
    }
}

/// A 30 pt squircle with a white symbol on one of the four category hues (Create, Settings,
/// Due today). It grows with the text size, the symbol inside it.
struct NinaIconTile: View {
    let symbol: String
    let hue: NinaTileHue
    @ScaledMetric private var side: CGFloat

    init(_ symbol: String, hue: NinaTileHue = .food, size: CGFloat = 30) {
        self.symbol = symbol
        self.hue = hue
        _side = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.5, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: side, height: side)
            .background(hue.color, in: .rect(cornerRadius: side * NinaRadius.tile / 30, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// What leads a `NinaRow`.
enum NinaRowIcon {
    case none
    /// A 30 pt icon tile: symbol and hue.
    case tile(String, NinaTileHue)
    /// A plain symbol in a colour (`.hierarchical`).
    case symbol(String, Color)
    /// A 40 pt badge with an emoji (foods, entries, saved meals), growing with the text size.
    case emoji(String)
}

/// What ends a `NinaRow`.
enum NinaRowAccessory {
    case none
    case chevron
    /// ⊕ (`RowAddButton`) with its accessibility label and action.
    case add(String, () -> Void)
    case toggle(Binding<Bool>)
    /// An ⓘ – outside the row's own tap area when the row is a button.
    case info(NinaInfo)
}

/// A list row: icon · title over subtitle (2 lines max) · trailing value · accessory; 52 pt high
/// at least. At the accessibility sizes the value moves under the title.
struct NinaRow: View {
    let icon: NinaRowIcon
    let title: String
    let subtitle: String?
    let value: String?
    let unit: String?
    let accessory: NinaRowAccessory

    @Environment(\.dynamicTypeSize) private var typeSize

    init(icon: NinaRowIcon = .none, title: String, subtitle: String? = nil, value: String? = nil,
         unit: String? = nil, accessory: NinaRowAccessory = .none) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.unit = unit
        self.accessory = accessory
    }

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            leading
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titles
                    valueView
                }
                Spacer(minLength: 0)
            } else {
                titles
                Spacer(minLength: NinaSpace.s)
                valueView
            }
            trailing
        }
        .frame(minHeight: 52)
    }

    @ViewBuilder
    private var leading: some View {
        switch icon {
        case .none:
            EmptyView()
        case .tile(let symbol, let hue):
            NinaIconTile(symbol, hue: hue)
        case .symbol(let symbol, let color):
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(color)
                .frame(minWidth: 30)
                .accessibilityHidden(true)
        case .emoji(let emoji):
            SymbolBadge(emoji, size: NinaBadge.row)
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(title)
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            }
        }
    }

    @ViewBuilder
    private var valueView: some View {
        if let value {
            MetricText(value: value, unit: unit, font: NinaFont.metricS, tint: Color.secondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch accessory {
        case .none:
            EmptyView()
        case .chevron:
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        case .add(let label, let action):
            RowAddButton(label, action: action)
        case .toggle(let isOn):
            Toggle(title, isOn: isOn)
                .labelsHidden()
        case .info(let info):
            InfoButton(info.title, info.text)
        }
    }
}

/// A stat row (check-in, phase review, compare): the label left, the number right with an
/// optional `StatusPill` under it (never squeezed beside it). Stacks label over value when narrow.
/// Without `status`, `tone` colours the number in its ink.
struct ValueRow: View {
    let label: String
    let value: String
    let unit: String?
    let tone: NinaTone?
    let status: String?
    let info: NinaInfo?

    init(label: String, value: String, unit: String? = nil, tone: NinaTone? = nil, status: String? = nil, info: NinaInfo? = nil) {
        self.label = label
        self.value = value
        self.unit = unit
        self.tone = tone
        self.status = status
        self.info = info
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
                labelView
                Spacer(minLength: NinaSpace.m)
                valueColumn(.trailing)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                labelView
                valueColumn(.leading)
            }
        }
    }

    @ViewBuilder
    private var labelView: some View {
        if let info {
            Text(label)
                .font(NinaFont.row)
                .info(info.title, info.text)
        } else {
            Text(label)
                .font(NinaFont.row)
        }
    }

    private func valueColumn(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: NinaSpace.xs) {
            MetricText(value: value, unit: unit, font: NinaFont.metricS, tint: status == nil ? tone?.ink : nil)
                .lineLimit(1)
            if let status {
                StatusPill(tone: tone ?? .neutral, text: status)
            }
        }
    }
}

/// A food row's label (Foods library, log results): name … kcal on the first line, alias ·
/// serving on the second – no two right-aligned columns fighting the name. At the accessibility
/// sizes the kcal moves under the name.
struct NinaFoodRow<Badge: View>: View {
    let title: String
    let detail: String?
    let value: String
    let unit: String
    let badge: Badge

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, detail: String? = nil, value: String, unit: String = "kcal", @ViewBuilder badge: () -> Badge) {
        self.title = title
        self.detail = detail
        self.value = value
        self.unit = unit
        self.badge = badge()
    }

    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.m) {
            badge
                // The row's line starts with the name, as on Today, not a few points into the
                // badge (where its emoji glyph begins).
                .alignmentGuide(.listRowSeparatorLeading) { (dimensions: ViewDimensions) -> CGFloat in
                    dimensions[HorizontalAlignment.trailing] + NinaSpace.m
                }
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                if typeSize.isAccessibilitySize {
                    name
                    energy
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                        name
                        Spacer(minLength: NinaSpace.s)
                        energy
                    }
                }
                if let detail {
                    Text(detail)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                }
            }
        }
    }

    private var name: some View {
        Text(title)
            .font(NinaFont.row)
            .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var energy: some View {
        MetricText(value: value, unit: unit, font: NinaFont.metricS)
            .lineLimit(1)
            .fixedSize()
    }
}

extension NinaFoodRow where Badge == EmptyView {
    init(_ title: String, detail: String? = nil, value: String, unit: String = "kcal") {
        self.init(title, detail: detail, value: value, unit: unit, badge: { EmptyView() })
    }
}
