import SwiftUI
import BinisoftKit
import NinaCore

// The ⓘ pieces of the body page, the body sheets, the photos and Nutrition: `InfoButton` and
// `.info` with a `BodyPageInfo` text (BodyPageInfo.swift), a card with its one ⓘ in the header
// (a `NinaCard`) and a stat with an ⓘ after its label.

extension InfoButton {
    /// The ⓘ with a body-page text.
    init(_ about: BodyPageInfo) {
        self.init(about.title, about.text)
    }
}

extension View {
    /// This view with an ⓘ right after it, from a body-page text.
    func info(_ about: BodyPageInfo) -> some View {
        info(about.title, about.text)
    }
}

extension BodyPageInfo {
    /// The card header's ⓘ.
    var ninaInfo: NinaInfo { NinaInfo(title, text) }

    /// One ⓘ for a card that explains several numbers: a short paragraph each, led by its name
    /// ("7-day average: …"). The first one's title names the popover.
    static func combined(_ parts: [BodyPageInfo], title: String? = nil) -> BodyPageInfo {
        guard let first = parts.first else { return BodyPageInfo(title: title ?? "", text: "") }
        guard parts.count > 1 else { return BodyPageInfo(title: title ?? first.title, text: first.text) }
        let text = parts.map { "\($0.title): \($0.text)" }.joined(separator: "\n\n")
        return BodyPageInfo(title: title ?? first.title, text: text)
    }
}

/// A content card with an ⓘ in its header: symbol (in the card's domain colour), title ⓘ, the
/// trailing text, the content. A `NinaCard` underneath (round 6: one ⓘ per card, in the header).
struct BodyPageInfoSection<Content: View>: View {
    let title: String
    var symbol: String?
    var trailing: String?
    let about: BodyPageInfo
    /// The header symbol's colour: `NinaColor.body` on the body page, the accent on Nutrition.
    var tint: Color = NinaColor.accent
    @ViewBuilder var content: Content

    var body: some View {
        NinaCard(title, symbol: symbol, tint: tint, value: trailing, info: about.ninaInfo) {
            content
        }
    }
}

/// A number with its label and an ⓘ after the label ("7-day average ⓘ"), the value in rounded
/// digits that roll when it changes.
struct BodyPageInfoStat: View {
    let title: String
    let value: String
    var detail: String?
    var tint: Color = .primary
    let about: BodyPageInfo

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(title)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .info(about)
            Text(value)
                .font(NinaFont.metricM)
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            if let detail {
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
