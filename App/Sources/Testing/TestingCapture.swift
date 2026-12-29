import SwiftUI
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The screen a testing note is about, taken the moment the note starts: Nina's window as it is
/// (with its sheets; on iPhone and iPad without the testing button, which lives in a window of its
/// own, and without the keyboard). PNG, at the screen's scale.
@MainActor
enum TestingCapture {
    #if os(iOS)
    /// Nina's own window (not the testing button's).
    static func appWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !($0 is TestingOverlayWindow) && !$0.isHidden && $0.windowLevel == .normal }
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    static func screen() -> Data? {
        guard let window = appWindow(), window.bounds.width > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat(for: window.traitCollection)
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        let image = renderer.image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        return image.pngData()
    }
    #elseif os(macOS)
    /// The main window with its title bar, and a sheet on it as a second picture.
    static func screens() -> [Data] {
        guard let window = MainWindow.existing else { return [] }
        var pictures: [Data] = []
        if let data = picture(of: window) { pictures.append(data) }
        var front = window
        while let sheet = front.attachedSheet {
            if let data = picture(of: sheet) { pictures.append(data) }
            front = sheet
        }
        return pictures
    }

    private static func picture(of window: NSWindow) -> Data? {
        guard let content = window.contentView else { return nil }
        // The frame view: the content with the title bar and toolbar.
        let view = content.superview ?? content
        guard view.bounds.width > 0, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }
    #endif
}

/// Where a note starts: the tab or sidebar page, the sheet, the day shown, the build and device.
@MainActor
enum TestingContextReader {
    static func read(app: AppModel) -> TestingContext {
        let place: String
        var page: String? = nil
        #if os(macOS)
        place = (app.sidebar?.title ?? "No page") + " (sidebar)"
        #else
        switch app.tab {
        case .today: place = "Today tab"
        case .foods:
            place = "Foods tab"
            page = app.foodsPage.title.lowercased()
        case .plan: place = "Plan tab"
        case .insights:
            place = "Progress tab"
            page = app.progressPage.title.lowercased()
        case .search: place = "Search tab"
        }
        #endif
        let screen = TestingContext.screenText(place: place, page: page, sheet: app.sheet.map(sheetName), tour: app.tour != nil)
        return TestingContext(screen: screen, day: TestingContext.dayText(app.selectedDay, today: app.today),
                              app: AppVersion.main.display, device: deviceModel, system: systemText,
                              appearance: appearance, textSize: textSize)
    }

    /// The sheet's case name ("aiChat", "addFood") – without its values (they may hold food names).
    static func sheetName(_ sheet: AppSheet) -> String {
        if let label = Mirror(reflecting: sheet).children.first?.label { return label }
        return String(describing: sheet)
    }

    /// "iPhone17,1", "iPad16,3", "Mac15,9" – the model, never the device's name.
    static var deviceModel: String {
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        #if os(iOS)
        // The simulator says its Mac's processor; the model it runs is in its environment.
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated + " (Simulator)" }
        #endif
        return machine.isEmpty ? "unknown" : machine
    }

    static var systemText: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let number = version.patchVersion > 0
            ? "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
            : "\(version.majorVersion).\(version.minorVersion)"
        #if os(macOS)
        return "macOS \(number)"
        #else
        return (UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS " : "iOS ") + number
        #endif
    }

    static var appearance: String {
        #if os(iOS)
        let style = TestingCapture.appWindow()?.traitCollection.userInterfaceStyle ?? UITraitCollection.current.userInterfaceStyle
        return style == .dark ? "Dark" : "Light"
        #else
        let match = (MainWindow.existing?.effectiveAppearance ?? NSApp.effectiveAppearance).bestMatch(from: [.aqua, .darkAqua])
        return match == .darkAqua ? "Dark" : "Light"
        #endif
    }

    /// The text size as Settings names it ("Large (default)", "Accessibility XL").
    static var textSize: String {
        #if os(iOS)
        switch UIApplication.shared.preferredContentSizeCategory {
        case .extraSmall: return "XS"
        case .small: return "S"
        case .medium: return "M"
        case .large: return "Large (default)"
        case .extraLarge: return "XL"
        case .extraExtraLarge: return "XXL"
        case .extraExtraExtraLarge: return "XXXL"
        case .accessibilityMedium: return "Accessibility M"
        case .accessibilityLarge: return "Accessibility L"
        case .accessibilityExtraLarge: return "Accessibility XL"
        case .accessibilityExtraExtraLarge: return "Accessibility XXL"
        case .accessibilityExtraExtraExtraLarge: return "Accessibility XXXL"
        default: return "Large (default)"
        }
        #else
        return ""
        #endif
    }
}
