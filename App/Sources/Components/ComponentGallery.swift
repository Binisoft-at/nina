import SwiftUI
import BinisoftKit

// The design system's gallery (round 6): every token and every component in every state, so CI
// screenshots review the system in light and dark (`-Demo -DemoScreen gallery`, then
// `gallery:<section>` for the other sections – Config/ci.env). Each section fits one iPhone screen.
// Made-up values only. On the Mac two sections sit side by side (gallery, gallery:nutrients,
// gallery:layout, gallery:buttons, gallery:rows, gallery:coach, gallery:charts, gallery:buddy cover
// all 16). Sections live in ComponentGallery+Sections.swift, ComponentGallery+Coach.swift,
// ComponentGallery+Empty.swift (round 7: `gallery:empty`), ComponentGallery+Buddy.swift (Nina,
// the buddy: `gallery:buddy` – avatars and states – and `gallery:buddyCards`) and
// ComponentGallery+Tiles.swift (round 9: `gallery:tiles`, `gallery:tileRows`).

/// A page of the gallery.
enum GallerySection: String, CaseIterable, Identifiable, Sendable {
    case colors, states, nutrients, type, layout, pills, buttons, cards, rows, entry, coach, gauges, charts, empty, buddy, buddyCards
    /// Round 9: the log sheet's "Your meals" tiles (`gallery:tiles`), then its one-meal row and
    /// the strip (`gallery:tileRows`).
    case tiles, tileRows

    var id: String { rawValue }

    var title: String {
        switch self {
        case .colors: "Colours"
        case .states: "States"
        case .nutrients: "Nutrients"
        case .type: "Type"
        case .layout: "Layout"
        case .pills: "Pills"
        case .buttons: "Buttons"
        case .cards: "Cards"
        case .rows: "Rows"
        case .entry: "Entry & Sheets"
        case .coach: "Ring & Meters"
        case .gauges: "Pace & Phases"
        case .charts: "Charts"
        case .empty: "Empty States"
        case .buddy: "Buddy"
        case .buddyCards: "Buddy Cards"
        case .tiles: "Meal Tiles"
        case .tileRows: "Meal Rows"
        }
    }

    /// The section shown beside this one on the Mac.
    var partner: GallerySection? {
        switch self {
        case .colors: return GallerySection.states
        case .nutrients: return GallerySection.type
        case .layout: return GallerySection.pills
        case .buttons: return GallerySection.cards
        case .rows: return GallerySection.entry
        case .coach: return GallerySection.gauges
        case .charts: return GallerySection.empty
        case .buddy: return GallerySection.buddyCards
        case .tiles: return GallerySection.tileRows
        default: return nil
        }
    }
}

/// Demo-only pages opened as a sheet by `-DemoScreen` (AppModel.applyLaunchOptions).
enum DemoPage: Hashable, Sendable {
    case gallery(GallerySection)
    /// Every widget face in frames (WidgetFacesPage.swift); one section of them (round 7:
    /// "widgets:<section>", each about one iPhone screen for CI), nil: all of them.
    case widgets(WidgetGallerySection?)

    var id: String {
        switch self {
        case .gallery(let section): "gallery-" + section.rawValue
        case .widgets(let section): section.map { "widgets-" + $0.rawValue } ?? "widgets"
        }
    }

    /// "gallery" → the first section, "gallery:<section>" → that one, "widgets" → every widget
    /// face, "widgets:<section>" → one section of them.
    static func demo(_ screen: String) -> DemoPage? {
        if screen == "widgets" { return .widgets(nil) }
        let widgetsPrefix = "widgets:"
        if screen.hasPrefix(widgetsPrefix) {
            guard let section = WidgetGallerySection(rawValue: String(screen.dropFirst(widgetsPrefix.count))) else { return nil }
            return .widgets(section)
        }
        if screen == "gallery" { return .gallery(.colors) }
        let prefix = "gallery:"
        guard screen.hasPrefix(prefix), let section = GallerySection(rawValue: String(screen.dropFirst(prefix.count))) else { return nil }
        return .gallery(section)
    }
}

/// The sheet for `AppSheet.demo`.
struct DemoPageSheet: View {
    let page: DemoPage

    var body: some View {
        switch page {
        case .gallery(let section):
            ComponentGallery(section: section)
        case .widgets(let section):
            WidgetFacesPage(section: section)
        }
    }
}

/// The gallery: a chip row to pick a section, then the section's cards.
struct ComponentGallery: View {
    @State private var section: GallerySection
    @Environment(\.dismiss) private var dismiss

    init(section: GallerySection = .colors) {
        _section = State(initialValue: section)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NinaSpace.m) {
                    picker
                    content
                }
                .padding(.horizontal, NinaSpace.l)
                .padding(.bottom, NinaSpace.xxl)
            }
            .background(NinaColor.screen)
            .navigationTitle("Design System")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .ninaConfirmTint()
                }
            }
        }
        .sheetFrame(minWidth: 920, minHeight: 560)
    }

    /// The sections as chips; the chosen one scrolled into view when the gallery opens (a
    /// `gallery:<section>` launch picks one far along the row).
    private var picker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: NinaSpace.s) {
                    ForEach(GallerySection.allCases) { (item: GallerySection) in
                        FilterChip(item.title, isOn: item == section) { section = item }
                            .id(item)
                    }
                }
                .padding(.vertical, NinaSpace.xs)
            }
            // Out to the screen's edges as it scrolls (the page's padding cut the chips there,
            // "La…"), the first chip still in line with the cards.
            .contentMargins(.horizontal, NinaSpace.l, for: .scrollContent)
            .padding(.horizontal, -NinaSpace.l)
            .onAppear {
                proxy.scrollTo(section, anchor: .center)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        #if os(macOS)
        HStack(alignment: .top, spacing: NinaSpace.l) {
            GallerySectionView(section: section)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            if let partner = section.partner {
                GallerySectionView(section: partner)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        #else
        GallerySectionView(section: section)
        #endif
    }
}

/// One section's cards.
struct GallerySectionView: View {
    let section: GallerySection

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            switch section {
            case .colors: GalleryColors()
            case .states: GalleryStates()
            case .nutrients: GalleryNutrients()
            case .type: GalleryType()
            case .layout: GalleryLayout()
            case .pills: GalleryPills()
            case .buttons: GalleryButtons()
            case .cards: GalleryCards()
            case .rows: GalleryRows()
            case .entry: GalleryEntry()
            case .coach: GalleryCoach()
            case .gauges: GalleryGauges()
            case .charts: GalleryCharts()
            case .empty: GalleryEmpty()
            case .buddy: GalleryBuddy()
            case .buddyCards: GalleryBuddyCards()
            case .tiles: GalleryTiles()
            case .tileRows: GalleryTiles(page: .rows)
            }
        }
    }
}

/// A card in the gallery: a small title and the samples.
struct GalleryCard<Content: View>: View {
    let title: String
    let spacing: CGFloat
    let content: Content

    init(_ title: String, spacing: CGFloat = NinaSpace.m, @ViewBuilder content: () -> Content) {
        self.title = title
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(title)
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
    }
}

/// A caption over a sample: the component's name and state.
struct GalleryCaption: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(NinaFont.micro)
            .foregroundStyle(.secondary)
    }
}
