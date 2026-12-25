import SwiftUI
import BinisoftKit
import NinaCore

// The parts of Import & Export's hub (round 6, ImportView.swift): the AI Package's forest strip,
// a prompt's Copy + share pair and the format chips.

/// The AI Package card's header: the brand's forest green with "AI Package · Recommended".
struct ImportAIPackageStrip: View {
    var body: some View {
        // On one line; where that doesn't fit (the large text sizes) "Recommended" goes under the
        // title, so neither word breaks.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.m) {
                symbol
                title
                Spacer(minLength: NinaSpace.s)
                badge
            }
            HStack(spacing: NinaSpace.m) {
                symbol
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    title
                    badge
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NinaColor.forestGradient)
    }

    private var symbol: some View {
        Image(systemName: "shippingbox.fill")
            .font(.title3)
            .foregroundStyle(NinaColor.lime)
            .accessibilityHidden(true)
    }

    private var title: some View {
        Text("AI Package")
            .font(NinaFont.cardTitle)
            .foregroundStyle(Color.white)
            .accessibilityAddTraits(.isHeader)
    }

    private var badge: some View {
        Text("Recommended")
            .font(NinaFont.label)
            .foregroundStyle(NinaColor.lime)
    }
}

/// Copy Prompt (`.bordered`, it says "Copied" once done) and a share button with only its symbol.
struct ImportPromptButtons: View {
    let copied: Bool
    let shareItem: String
    /// VoiceOver's name for the share button ("Share the Setup Prompt").
    let shareLabel: String
    let onCopy: () -> Void

    var body: some View {
        HStack(spacing: NinaSpace.s) {
            Button(action: onCopy) {
                NinaButtonLabel(copied ? "Copied – Paste It into Any AI" : "Copy Prompt", symbol: copied ? "checkmark" : "doc.on.doc")
            }
            .ninaCardAction()
            .contentTransition(.symbolEffect(.replace))
            ShareLink(item: shareItem) {
                Image(systemName: "square.and.arrow.up")
                    .frame(minWidth: 20, minHeight: 20)
            }
            .buttonStyle(.bordered)
            .tint(NinaColor.accentInk)
            .accessibilityLabel(shareLabel)
            .disabled(shareItem.isEmpty)
            Spacer(minLength: 0)
        }
        // The row's line starts at the card's edge, under the button (it followed the button's
        // title, past its icon, and looked indented).
        .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
        .sensoryFeedback(NinaHaptic.success, trigger: copied) { _, now in now }
    }
}

/// The formats as chips (they wrap and grow with the text size, which a segmented control can't).
struct ImportFormatChips: View {
    @Binding var kind: ImportKind

    var body: some View {
        NinaFlow {
            ForEach(ImportKind.allCases) { (option: ImportKind) in
                FilterChip(option.shortTitle, isOn: option == kind) {
                    kind = option
                }
                .accessibilityLabel(option.title)
            }
        }
        .padding(.vertical, NinaSpace.xxs)
        // The row's line starts at the card's edge, under the first chip (it followed that chip's
        // text and looked indented).
        .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
        .sensoryFeedback(NinaHaptic.selection, trigger: kind)
    }
}
