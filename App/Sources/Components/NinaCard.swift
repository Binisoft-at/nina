import SwiftUI

// NinaCard – the content card (round 6, §5.6): everything you read sits on a solid card; glass is
// only for what floats. Radius 26 on iOS (the iOS 26 list-section corner), 12 on the Mac.
//
//     NinaCard("Weight", symbol: "scalemass.fill", tint: NinaColor.body,
//              status: StatusPill(tone: .onTrack, text: "On track"),
//              info: NinaInfo("7-day average", "Your morning weights of the last 7 days, averaged.")) {
//         MetricText(value: "67.1", unit: "kg", font: NinaFont.metricL)
//     }
//     NinaCard("Check-in", symbol: "checklist", action: { app.present(.checkIn(week)) }) { … }  // tappable
//     someView.ninaCard()                     // a custom card
//     cardView.ninaListCard()                 // a card as a List row (no insets, no background)

/// An ⓘ's title and text: one per card, in its header.
struct NinaInfo {
    let title: String
    let text: String

    init(_ title: String, _ text: String) {
        self.title = title
        self.text = text
    }
}

/// A card with an optional header (symbol in the card's domain colour · title · trailing value or
/// status · one ⓘ), the content and an optional footer note. With `action` the whole card is a
/// button (pressed: 0.98 scale) with a chevron in the header – it then shows no ⓘ (put the
/// explanation where the card leads).
struct NinaCard<Content: View>: View {
    let title: String?
    let symbol: String?
    let tint: Color
    let value: String?
    let status: StatusPill?
    let info: NinaInfo?
    let footer: String?
    let padding: CGFloat
    let action: (() -> Void)?
    let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String? = nil, symbol: String? = nil, tint: Color = NinaColor.accent, value: String? = nil,
         status: StatusPill? = nil, info: NinaInfo? = nil, footer: String? = nil, padding: CGFloat = NinaSpace.l,
         action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.value = value
        self.status = status
        self.info = info
        self.footer = footer
        self.padding = padding
        self.action = action
        self.content = content()
    }

    var body: some View {
        if let action {
            Button(action: action) {
                card(showsInfo: false)
            }
            .buttonStyle(NinaCardButtonStyle())
        } else {
            card(showsInfo: true)
        }
    }

    private var hasHeader: Bool {
        title != nil || symbol != nil || value != nil || status != nil || action != nil
    }

    private func card(showsInfo: Bool) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            if hasHeader {
                header(showsInfo: showsInfo)
            }
            content
            if let footer {
                Text(footer)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard(padding: padding)
    }

    @ViewBuilder
    private func header(showsInfo: Bool) -> some View {
        if typeSize.isAccessibilitySize {
            // Still on one line when it fits ("Due today  2"); stacked only when it doesn't.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    titleLine(showsInfo: showsInfo)
                    Spacer(minLength: NinaSpace.s)
                    trailing
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    titleLine(showsInfo: showsInfo)
                    trailing
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                titleLine(showsInfo: showsInfo)
                Spacer(minLength: NinaSpace.s)
                trailing
            }
        }
    }

    private func titleLine(showsInfo: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            if let symbol {
                Image(systemName: symbol)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(tint)
            }
            if let title {
                Text(title)
                    .font(NinaFont.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            if showsInfo, let info {
                InfoButton(info.title, info.text)
            }
        }
    }

    @ViewBuilder
    private var trailing: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            if let value {
                Text(value)
                    .font(NinaFont.metricXS)
                    .foregroundStyle(.secondary)
            }
            if let status {
                status
            }
            if action != nil {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A tappable card: pressed = 0.98 scale and 4 % darker, `NinaMotion.snappy`.
struct NinaCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(NinaMotion.snappy, value: configuration.isPressed)
            .contentShape(.rect(cornerRadius: NinaRadius.card, style: .continuous))
    }
}

extension View {
    /// A content card: padding (16; the hero 20), `NinaColor.card`, radius `NinaRadius.card`. No shadow.
    func ninaCard(padding: CGFloat = NinaSpace.l) -> some View {
        self
            .padding(padding)
            .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
    }

    /// An element inside a card (tile, inner panel): `NinaColor.inner`, radius `NinaRadius.inner`.
    func ninaInner(padding: CGFloat = NinaSpace.m) -> some View {
        self
            .padding(padding)
            .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    /// A card as a `List` row: no insets, no row background, no separator (Today's pattern).
    func ninaListCard(vertical: CGFloat = NinaSpace.xs) -> some View {
        self
            .listRowInsets(EdgeInsets(top: vertical, leading: 0, bottom: vertical, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
