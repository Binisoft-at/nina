import SwiftUI

// Nina's surfaces on iPhone and iPad (1.7.0, Unison Buddy design): warm paper white and navy
// instead of the system's grouped grey and black. A List or Form shows `NinaColor.screen` behind
// its rows (`.ninaListSurface()`), and every row sits on `NinaColor.card` (`.ninaRowSurface()` on
// each Section, or on a row that brings its own background – then the row's colour is laid over
// the card, see `ninaRowSurface(_:)`). On the Mac both are no-ops: its windows keep the system's
// colours (and the watch has its own views). Never a Section-level and a row-level row background
// together: which one wins is not something to rely on.
//
// On iPhone and iPad the card colour reaches one pixel below the row (`CardFill`). A row whose
// height isn't a whole number of pixels can get a cell one pixel taller than its background, and
// that last pixel row showed the page colour as a thin line across the card, right under the row's
// separator (Settings → Food names, the Nutrients sheet's Energy row, the first food in Adjust &
// Log and the first phase in My Plan at large text). In such a cell the extra pixel fills that
// line; in the others it meets the next row's card of the same colour, or the card's rounded
// corner cuts it off.

extension View {
    /// A List or Form (or a ScrollView page) on Nina's page colour. Put it on the List itself. A
    /// sheet's plain states (loading, "not found", a `ContentUnavailableView` instead of the Form)
    /// take it too, so the sheet doesn't change colour when its Form appears.
    func ninaListSurface() -> some View {
        modifier(NinaListSurface())
    }

    /// Rows on Nina's card colour. Put it on a Section (it reaches every row in it) or on a row.
    func ninaRowSurface() -> some View {
        modifier(NinaRowSurface(overlay: nil, tinted: false))
    }

    /// A row with its own background (a selection tint, a highlight): the tint laid over the card,
    /// so the row still matches the others. `nil` is the plain card.
    func ninaRowSurface(_ tint: Color?) -> some View {
        modifier(NinaRowSurface(overlay: tint, tinted: true))
    }

    /// A row with a background view of its own (a gradient, a shape): drawn over the card.
    func ninaRowSurface<Background: View>(@ViewBuilder _ background: () -> Background) -> some View {
        modifier(NinaRowBackgroundSurface(background: background()))
    }
}

private struct NinaListSurface: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .scrollContentBackground(.hidden)
            .background(NinaColor.screen.ignoresSafeArea())
        #else
        content
        #endif
    }
}

private struct NinaRowSurface: ViewModifier {
    var overlay: Color?
    /// A tinted row (`ninaRowSurface(_:)`). Fixed per call site, so the Mac's branch never flips
    /// while the tint comes and goes (that would give the row a new identity: its state, focus and
    /// symbol transitions reset).
    var tinted: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        content.listRowBackground(
            ZStack {
                CardFill()
                if let overlay { overlay }
            }
        )
        #else
        // The Mac as before: a tinted row sets its tint (nil: the system's row), a plain one nothing.
        if tinted {
            content.listRowBackground(overlay)
        } else {
            content
        }
        #endif
    }
}

private struct NinaRowBackgroundSurface<Background: View>: ViewModifier {
    var background: Background

    func body(content: Content) -> some View {
        #if os(iOS)
        content.listRowBackground(
            ZStack {
                CardFill()
                background
            }
        )
        #else
        content.listRowBackground(background)
        #endif
    }
}

#if os(iOS)
/// A row's card colour, reaching one pixel below the row (see the top of this file). Only the card
/// does: a tint or a background view laid over it keeps the row's own size.
private struct CardFill: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        NinaColor.card
            .padding(.bottom, -1 / max(displayScale, 1))
    }
}
#endif
