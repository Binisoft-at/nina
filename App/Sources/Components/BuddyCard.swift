import SwiftUI
import NinaCore

// BuddyCard (Unison Buddy Design System v1.0, shared UI components): Nina explains, invites or
// asks – on a normal card, beside the data, never over it. Anatomy: an optional small context
// label ("Nina's take" on text the AI wrote), a short headline, one or two sentences, at most one
// primary and one secondary action, and the figure beside the text – 96 pt in full, 56 in compact,
// none when quiet; at the accessibility text sizes 48 above the text in full and none in compact
// (`BuddyPresence.cardFigure(largeText:)`). No fixed height: the text grows, the figure shrinks
// first. Without a figure the variant's symbol sits before the headline, so the kind of card never
// depends on the picture. VoiceOver reads label, headline and text as one element; the actions
// follow as buttons.
//
// Proactive cards (an observation, an invitation nobody asked for) show only while
// `presence.showsProactiveHints`; a card that answers something the person did always shows.
//
//     BuddyCard(variant: .needsInformation, title: "The amount is missing",
//               message: "Add it, or log the meal as an estimate.", presence: BuddyPresence.current(app)) {
//         Button("Add Amount") { … }.ninaCardAction()
//         Button("Log as Estimate") { … }.ninaLink()
//     }
//     BuddyCard(variant: .insight, context: BuddyCardVariant.aiContext, title: …, message: …, presence: presence)

/// What a buddy card does: it decides the figure's state and the symbol that stands in for it.
enum BuddyCardVariant: String, CaseIterable, Sendable {
    /// An observation backed by the data ("Protein was below your target on 4 of 7 days").
    case insight
    /// A small, optional next step.
    case invitation
    /// Looking back on a day or a week.
    case reflection
    /// A confirmed result (only after the save went through).
    case celebration
    /// Something is missing to go on (an amount, a unit).
    case needsInformation

    /// The figure's state on the card.
    var state: NinaBuddyState {
        switch self {
        case .insight: .explaining
        case .invitation: .encouraging
        case .reflection: .idle
        case .celebration: .celebrating
        case .needsInformation: .uncertain
        }
    }

    /// Before the headline when no figure shows.
    var symbol: String {
        switch self {
        case .insight: "lightbulb"
        case .invitation: "arrow.forward.circle"
        case .reflection: "text.quote"
        case .celebration: "checkmark.circle"
        case .needsInformation: "questionmark.circle"
        }
    }

    /// The context label of text the AI wrote: an interpretation, not a measured value.
    static let aiContext = "Nina's take"

    /// The gallery's name for it.
    var title: String {
        switch self {
        case .insight: "Insight"
        case .invitation: "Invitation"
        case .reflection: "Reflection"
        case .celebration: "Celebration"
        case .needsInformation: "Needs information"
        }
    }
}

/// A card in Nina's voice: context, headline, one or two sentences, up to two actions, and the
/// figure as Settings → Nina on screen says. Style the actions yourself: the primary one
/// `.ninaCardAction()`, the secondary one `.ninaLink()`.
struct BuddyCard<Actions: View>: View {
    let variant: BuddyCardVariant
    let context: String?
    let title: String
    let message: String
    let presence: BuddyPresence
    let actions: Actions
    /// False for the card without actions (no empty row under the text).
    var hasActions = true

    @Environment(\.dynamicTypeSize) private var typeSize

    init(variant: BuddyCardVariant, context: String? = nil, title: String, message: String, presence: BuddyPresence,
         @ViewBuilder actions: () -> Actions) {
        self.variant = variant
        self.context = context
        self.title = title
        self.message = message
        self.presence = presence
        self.actions = actions()
    }

    var body: some View {
        let largeText = typeSize.isAccessibilitySize
        let figure: CGFloat? = presence.cardFigure(largeText: largeText).map { CGFloat($0) }
        // Above the text at the accessibility sizes, beside it otherwise.
        let layout: AnyLayout = largeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: NinaSpace.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: NinaSpace.m))
        layout {
            if let figure {
                NinaBuddyAvatar(size: figure, state: variant.state)
            }
            content(showsSymbol: figure == nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
        .accessibilityElement(children: .contain)
    }

    private func content(showsSymbol: Bool) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                if let context {
                    Text(context)
                        .font(NinaFont.label)
                        .foregroundStyle(NinaColor.accentInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    if showsSymbol {
                        Image(systemName: variant.symbol)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(NinaColor.accent)
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .font(NinaFont.cardTitle)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(message)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if hasActions {
                // Side by side where they fit, else one under the other (large text).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: NinaSpace.m) { actions }
                    VStack(alignment: .leading, spacing: NinaSpace.s) { actions }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension BuddyCard where Actions == EmptyView {
    /// A card without actions.
    init(variant: BuddyCardVariant, context: String? = nil, title: String, message: String, presence: BuddyPresence) {
        self.init(variant: variant, context: context, title: title, message: message, presence: presence) {
            EmptyView()
        }
        hasActions = false
    }
}
