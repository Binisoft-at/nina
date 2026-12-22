import SwiftUI
import NinaCore

// The gallery's buddy sections (Unison Buddy Design System v1.0): `-DemoScreen gallery:buddy` –
// the original render as tile and circle at 24, 32, 48, 64 and 120 pt, every state by name (Nod
// plays the one nod after a confirmed save), on emerald and on glass, and as the Ask Nina button –
// and `gallery:buddyCards`: BuddyCard full, compact and quiet, then every variant at the presence
// picked above them. Made-up text; the buttons do nothing.

struct GalleryBuddy: View {
    /// Bumped by Nod: the celebrating avatar nods once.
    @State private var nods = 0

    private static let sizes: [CGFloat] = [24, 32, 48, 64]

    var body: some View {
        GalleryCard("NinaBuddyAvatar · tile and circle") {
            ForEach(NinaBuddyShape.allCases, id: \.self) { (shape: NinaBuddyShape) in
                HStack(alignment: .bottom, spacing: NinaSpace.l) {
                    ForEach(Self.sizes, id: \.self) { (size: CGFloat) in
                        sample(size: size, shape: shape)
                    }
                }
            }
            HStack(alignment: .bottom, spacing: NinaSpace.l) {
                sample(size: 120, shape: .tile)
                sample(size: 120, shape: .circle)
            }
        }
        GalleryCard("States · 48 pt circle (a tile doesn't lean)") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: NinaSpace.m)], alignment: .leading,
                      spacing: NinaSpace.m) {
                ForEach(NinaBuddyState.allCases, id: \.self) { (state: NinaBuddyState) in
                    VStack(spacing: NinaSpace.xs) {
                        NinaBuddyAvatar(size: 48, state: state, shape: .circle, celebrate: state == .celebrating ? nods : 0)
                            .frame(height: 56)
                        GalleryCaption(state.title)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Button("Nod", systemImage: "checkmark") { nods += 1 }
                .ninaCardAction()
        }
        GalleryCard("On emerald · on glass · Ask Nina button") {
            HStack(spacing: NinaSpace.l) {
                NinaBuddyAvatar(size: 48)
                    .padding(NinaSpace.m)
                    .background(NinaColor.forestGradient, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
                NinaBuddyAvatar(size: 48, shape: .circle)
                    .padding(NinaSpace.m)
                    .ninaGlass(in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
                NinaBuddyButton {}
            }
        }
    }

    private func sample(size: CGFloat, shape: NinaBuddyShape) -> some View {
        VStack(spacing: NinaSpace.xs) {
            NinaBuddyAvatar(size: size, shape: shape)
            GalleryCaption("\(Int(size))")
        }
    }
}

struct GalleryBuddyCards: View {
    /// The presence of the variant cards (the picker above them).
    @State private var presence: BuddyPresence = .compact

    var body: some View {
        GalleryCaption("BuddyCard · Full · Compact · Quiet")
        ForEach(BuddyPresence.allCases, id: \.self) { (item: BuddyPresence) in
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                GalleryCaption(item.title)
                Self.card(.needsInformation, presence: item)
            }
        }
        GalleryCaption("Every variant")
        Picker("Nina on screen", selection: $presence) {
            ForEach(BuddyPresence.allCases, id: \.self) { (item: BuddyPresence) in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        ForEach(BuddyCardVariant.allCases, id: \.self) { (variant: BuddyCardVariant) in
            Self.card(variant, presence: presence)
        }
    }

    /// A made-up card of each variant, in Nina's words: plain, short, no verdict on food.
    @ViewBuilder
    static func card(_ variant: BuddyCardVariant, presence: BuddyPresence) -> some View {
        switch variant {
        case .insight:
            BuddyCard(variant: .insight, context: BuddyCardVariant.aiContext, title: "Protein under target on 4 of 7 days",
                      message: "Mostly on rest days. I can show you those days and their meals.", presence: presence) {
                Button("Show Days") {}.ninaCardAction()
            }
        case .invitation:
            BuddyCard(variant: .invitation, title: "Log today’s first meal",
                      message: "Just describe it in one line, like “2 eggs and a toast”.", presence: presence) {
                Button("Log a Meal") {}.ninaCardAction()
                Button("Not Now") {}.ninaLink()
            }
        case .reflection:
            BuddyCard(variant: .reflection, context: "This week", title: "Six of seven days logged",
                      message: "Tuesday has no entries yet. You can add it any time.", presence: presence)
        case .celebration:
            BuddyCard(variant: .celebration, title: "Meal saved",
                      message: "You can change the amounts any time.", presence: presence) {
                Button("Show Meal") {}.ninaCardAction()
            }
        case .needsInformation:
            BuddyCard(variant: .needsInformation, title: "The amount is missing",
                      message: "Add it, or log the meal as an estimate.", presence: presence) {
                Button("Add Amount") {}.ninaCardAction()
                Button("Log as Estimate") {}.ninaLink()
            }
        }
    }
}
