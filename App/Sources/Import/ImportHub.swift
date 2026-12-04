import SwiftUI
import BinisoftKit
import NinaCore

// The parts of Import & Export's hub (round 6, ImportView.swift): the AI Package's forest strip,
// a prompt's Copy + share pair and the format chips.

/// The AI Package card's header: the brand's forest green with "AI Package · Recommended".
struct ImportAIPackageStrip: View {
    var body: some View {
        HStack(spacing: NinaSpace.m) {
            Image(systemName: "shippingbox.fill")
                .font(.title3)
                .foregroundStyle(NinaColor.lime)
                .accessibilityHidden(true)
            Text("AI Package")
                .font(NinaFont.cardTitle)
                .foregroundStyle(Color.white)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: NinaSpace.s)
            Text("Recommended")
                .font(NinaFont.label)
                .foregroundStyle(NinaColor.lime)
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NinaColor.forestGradient)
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
        .sensoryFeedback(NinaHaptic.selection, trigger: kind)
    }
}
