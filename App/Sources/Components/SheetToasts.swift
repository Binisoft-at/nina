import SwiftUI
import Observation
import BinisoftKit

// One toast host per visible layer: the window shows the toasts while no app sheet is up, an app
// sheet (`SheetContent`) while it is – also the Undo of a save that just opened the next sheet.
// Screens that can stand alone (the plan editor and Goals in the Mac Settings window) host their
// own, but not inside an app sheet or the Settings window's host, so a toast never shows twice.
// On the Mac the main window's host is silent while the Settings window is key (MainWindow.swift).

extension ToastCenter {
    /// Always empty: what a host shows while another host shows the toasts.
    static let silent = ToastCenter()
}

/// How far toasts sit above the bottom edge.
enum NinaToastInset {
    #if os(macOS)
    /// The main window.
    static let window: CGFloat = 72
    /// A sheet: above the button row macOS puts at a sheet's bottom.
    static let sheet: CGFloat = 64
    #else
    /// The window: above the tab bar and Today's bar with the calories left (its bottom accessory).
    static let window: CGFloat = 128
    /// A sheet: above a pinned bottom button such as Add · 105 kcal or the measure pages' Next.
    static let sheet: CGFloat = 84
    #endif
}

private struct ToastsShownAboveKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside an app sheet, which shows the toasts itself.
    var toastsShownAbove: Bool {
        get { self[ToastsShownAboveKey.self] }
        set { self[ToastsShownAboveKey.self] = newValue }
    }
}

/// See `View.ownToasts(_:)`.
private struct OwnToasts: ViewModifier {
    let center: ToastCenter
    @Environment(\.toastsShownAbove) private var shownAbove

    func body(content: Content) -> some View {
        content.toasts(shownAbove ? ToastCenter.silent : center, bottomPadding: NinaToastInset.sheet)
    }
}

extension View {
    /// The toasts of a screen that is also shown outside an app sheet (the Mac Settings window):
    /// here, unless an app sheet around it shows them already.
    func ownToasts(_ center: ToastCenter) -> some View {
        modifier(OwnToasts(center: center))
    }

    /// An app sheet's toast host (`SheetContent`): screens inside leave the toasts to it. A
    /// screen with its own bar at the bottom (the log sheet's field) says how tall it is in
    /// `SheetBottomBar`, and the toasts sit right above that bar.
    func sheetToasts(_ center: ToastCenter) -> some View {
        modifier(SheetToastHost(center: center))
    }
}

/// Round 9: a sheet's own bar at its bottom edge – the log sheet's field and its suggestions
/// (`LogComposer`) – and how tall it is, so the sheet's toasts sit above it instead of over it.
/// `sheetToasts` puts one into the environment; 0 = no such bar (the toasts sit where they always did).
@MainActor
@Observable
final class SheetBottomBar {
    var height: CGFloat = 0
}

private struct SheetToastHost: ViewModifier {
    let center: ToastCenter
    @State private var bar = SheetBottomBar()

    func body(content: Content) -> some View {
        content
            .environment(bar)
            .toasts(center, bottomPadding: bar.height > 0 ? bar.height + NinaSpace.s : NinaToastInset.sheet)
            .environment(\.toastsShownAbove, true)
    }
}
