import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// Nina's design tokens ("Calm precision", round 6): colour, type, spacing, radii, materials,
// elevation, motion and haptics. One file, compiled into the iPhone/iPad and Mac app, the watch
// app and both widget extensions (Shared/UI is in every target of project.yml) – so SwiftUI only,
// UIKit/AppKit behind #if, never BinisoftKit (the widgets link only BinisoftKitCore).
//
// Rules
// - No hex literal and no .orange/.green/.purple outside this file: use NinaColor / NinaTone
//   (food tiles: NinaTheme+Food.swift). A design lint in the Core tests (DesignLintTests) checks
//   App/Sources for colour literals and .font(.caption…).
// - Colours have a light, a dark and (where it matters) an Increase Contrast value. The watch has
//   no appearance traits and always uses the dark value.
// - Unison Buddy (1.7.0): the brand greens and the surfaces are the suite's semantic tokens for Nina
//   (Unison Buddy Design System 1.0: brand #16835F, accent text #126B4D / #8DDDC0). Text stays the
//   system's (vibrancy, Increase Contrast). The surfaces are Unison's paper white and navy on
//   iPhone and iPad – every List and Form takes them through `.ninaListSurface()` /
//   `.ninaRowSurface()`, so cards match the rows next to them – and the system's on the Mac and
//   the watch. The buddy's own colours (the pear) never become text or button colours.
// - Words in SF Pro, numbers in SF Pro Rounded with monospaced digits (NinaFont).
// - The gallery (`-Demo -DemoScreen gallery`, App/Sources/Components/ComponentGallery.swift)
//   shows every token; CI screenshots review it in light and dark.

// MARK: - Hex values

/// A colour's sRGB values: light, dark and the optional Increase Contrast variants, each with an
/// opacity (tracks and planned beads are translucent).
struct NinaHex: Hashable, Sendable {
    let light: UInt32
    let dark: UInt32
    var lightHC: UInt32? = nil
    var darkHC: UInt32? = nil
    var lightAlpha: Double = 1
    var darkAlpha: Double = 1
    var lightHCAlpha: Double? = nil
    var darkHCAlpha: Double? = nil

    /// The value and opacity for one appearance.
    func resolved(dark isDark: Bool, highContrast: Bool) -> (hex: UInt32, alpha: Double) {
        if isDark {
            if highContrast { return (darkHC ?? dark, darkHCAlpha ?? darkAlpha) }
            return (dark, darkAlpha)
        }
        if highContrast { return (lightHC ?? light, lightHCAlpha ?? lightAlpha) }
        return (light, lightAlpha)
    }

    /// 0xRRGGBB as 0…1 components.
    static func components(_ hex: UInt32) -> (red: Double, green: Double, blue: Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    /// "#126B4D"
    static func text(_ hex: UInt32) -> String {
        let digits = String(hex, radix: 16, uppercase: true)
        return "#" + String(repeating: "0", count: max(0, 6 - digits.count)) + digits
    }
}

/// WCAG 2.x contrast, for the gallery and reviews (text tokens must reach 4.5 : 1, graphics 3 : 1).
enum NinaContrast {
    static func luminance(_ hex: UInt32) -> Double {
        let parts = NinaHex.components(hex)
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(parts.red) + 0.7152 * channel(parts.green) + 0.0722 * channel(parts.blue)
    }

    static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let a = luminance(first)
        let b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `foreground` at `alpha` over an opaque `background` (a tinted pill over a card).
    static func over(_ foreground: UInt32, alpha: Double, on background: UInt32) -> UInt32 {
        var result: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] {
            let front = Double((foreground >> shift) & 0xFF)
            let back = Double((background >> shift) & 0xFF)
            let mixed = (front * alpha + back * (1 - alpha)).rounded()
            result |= UInt32(min(max(mixed, 0), 255)) << shift
        }
        return result
    }

    /// "6.49 : 1"
    static func text(_ ratio: Double) -> String {
        ratio.formatted(.number.precision(.fractionLength(2))) + " : 1"
    }
}

/// Every colour token's values (§4.4 of the round-6 concept). `NinaColor` turns them into colours;
/// the gallery prints them with their contrast.
enum NinaPalette {
    // Brand (Unison: accent text and action fill #126B4D light, accent text #8DDDC0 dark, brand
    // #16835F). The accent is also the app's tint, and iOS fills its own prominent controls with the
    // tint under a white label (a sheet's ✓, swipe actions, a selected date), so dark takes an
    // emerald between the brand and the mint: 6.59 : 1 on the navy card, 5.53 on an inner panel,
    // white on it 2.35 (the mint would leave 1.59; prominent buttons take `actionFill` instead).
    // Light: 6.49 on a card, 6.06 on the screen, white on it 6.49. Increase Contrast on a card:
    // 8.25 light, 8.11 dark.
    static let accent = NinaHex(light: 0x126B4D, dark: 0x3DBE8C, lightHC: 0x0B5A3E, darkHC: 0x5BD0A4)
    /// Accent text on an accent-tinted background (pill, chip), and the watch's tint: Unison's
    /// accent text – 5.26 : 1 on the 14 % accent tint over a card (4.93 over the screen), the mint
    /// 6.48 on the 22 % tint over the navy card in dark (9.76 on the card).
    static let accentInk = NinaHex(light: 0x126B4D, dark: 0x8DDDC0, lightHC: 0x0B5A3E, darkHC: 0xA9EBD3)
    /// White labels only (Nina's rule), so dark takes Unison's brand green, not its mint action
    /// fill (which carries dark text): white on it 6.49 : 1 light, 4.72 dark (HC 8.25 / 6.49).
    static let actionFill = NinaHex(light: 0x126B4D, dark: 0x16835F, lightHC: 0x0B5A3E, darkHC: 0x126B4D)
    /// The icon's emerald backdrop (its deep side): white 7.30 : 1, white at 78 % 5.11, lime 5.67,
    /// the mint `accentInk` (the watch's titles) 4.60.
    static let forest = NinaHex(light: 0x0B6250, dark: 0x0B6250)
    /// The deep end of the forest gradient (widget and watch backgrounds).
    static let forestDeep = NinaHex(light: 0x07463A, dark: 0x07463A)
    static let lime = NinaHex(light: 0xC8F25A, dark: 0xC8F25A)
    /// The calorie ring runs from a leaf green to the accent (light: 4.04 → 6.49 : 1 on a card), in
    /// dark from the buddy's pear green to the emerald (8.91 → 6.59 on the navy card, 4.20 → 3.11 on
    /// forest).
    static let ringStart = NinaHex(light: 0x3F8F3A, dark: 0xAAD25B)
    static let ringEnd = accent
    static let ringTrack = NinaHex(light: accent.light, dark: accent.dark, lightHC: accent.lightHC, darkHC: accent.darkHC,
                                   lightAlpha: 0.14, darkAlpha: 0.18, lightHCAlpha: 0.24, darkHCAlpha: 0.28)
    static let planned = NinaHex(light: accent.light, dark: accent.dark, lightAlpha: 0.45, darkAlpha: 0.5)

    // States
    static let outside = NinaHex(light: 0xC25A08, dark: 0xFF9F45)
    static let outsideInk = NinaHex(light: 0x8F4A00, dark: 0xFFAA59)
    static let under = NinaHex(light: 0x6B7C99, dark: 0x9BAAC6)
    static let underInk = NinaHex(light: 0x4D5B73, dark: 0xB1BDD3)
    static let alert = NinaHex(light: 0xD92D20, dark: 0xFF6961)
    static let alertInk = NinaHex(light: 0xA2190F, dark: 0xFF958F)
    static let body = NinaHex(light: 0x4B48C6, dark: 0x8E8CFF)
    static let bodyInk = NinaHex(light: 0x3B38A8, dark: 0xB1AFFF)
    /// The favourite star (round 7): a deep gold that reaches 4 : 1 on a light card, a bright
    /// gold on a dark one. A symbol colour (also the Favorite swipe action's fill, white symbol).
    static let favorite = NinaHex(light: 0xA87400, dark: 0xFFC83D, lightHC: 0x7F5700, darkHC: 0xFFD76A)

    // Nutrients: the fill (rings, bars, chart marks) and the ink (text of the same hue). 1.7.0: the
    // inks of states and nutrients a step lighter in dark (fat and water a step deeper in light), and
    // under, protein, fat, sugar, saturated fat and salt one more step in dark for Unison's navy:
    // each reaches 4.5 : 1 on its own tint over a card, the screen and an inner panel (dark: 4.56 or
    // more over the navy inner panel, 5.3 over the card).
    static let protein = NinaHex(light: 0x2F6BEA, dark: 0x6EA2FF)
    static let proteinInk = NinaHex(light: 0x1F4FB8, dark: 0x95BBFF)
    static let carbs = NinaHex(light: 0xC27C00, dark: 0xFFBA3B)
    static let carbsInk = NinaHex(light: 0x8A5300, dark: 0xFFBA3B)
    static let fat = NinaHex(light: 0xE5534B, dark: 0xFF7B70)
    static let fatInk = NinaHex(light: 0xAD342D, dark: 0xFF9C93)
    /// Teal shifted toward cyan (1.7.0) so it stays apart from the new emerald accent next to it in
    /// the rings (ΔE2000 20.5 light, 20.1 dark; the old teal would have been 17.1 / 12.4) and from
    /// the mint text, while water stays bluer.
    static let fiber = NinaHex(light: 0x0A9396, dark: 0x22CFD8)
    static let fiberInk = NinaHex(light: 0x086B70, dark: 0x38D4DC)
    static let sugar = NinaHex(light: 0xD9468F, dark: 0xFF7EC0)
    static let sugarInk = NinaHex(light: 0xA8326C, dark: 0xFF9ACD)
    /// The only purple: saturated and trans fat.
    static let saturatedFat = NinaHex(light: 0x8B5CF6, dark: 0xB69CFF)
    static let saturatedFatInk = NinaHex(light: 0x6D3FD9, dark: 0xC6B2FF)
    static let salt = NinaHex(light: 0x727B8A, dark: 0xA3ABB8)
    static let saltInk = NinaHex(light: 0x4D5563, dark: 0xB6BDC7)
    static let water = NinaHex(light: 0x0B8BC0, dark: 0x45C8F5)
    static let waterInk = NinaHex(light: 0x08668D, dark: 0x5BCFF6)
    static let alcohol = NinaHex(light: 0x9E59BF, dark: 0x9E59BF)
    static let caffeine = NinaHex(light: 0x8C6140, dark: 0x8C6140)

    // Surfaces. iPhone and iPad (1.7.0, Unison): warm paper white and navy – the page, a card or
    // list row, a raised panel inside a card. Every List and Form takes them over through
    // `.ninaListSurface()` and `.ninaRowSurface()` (App/Sources/Components/NinaSurfaces.swift), so a
    // card always matches the row beside it. Increase Contrast only darkens the page. The Mac keeps
    // its window and control colours and the watch its black (the values below are what they are,
    // for the gallery's contrast).
    static let screen = NinaHex(light: 0xF8F7F4, dark: 0x111727, lightHC: 0xEFEDE8, darkHC: 0x0B101D)
    static let card = NinaHex(light: 0xFFFFFF, dark: 0x1B2438)
    static let inner = NinaHex(light: 0xEFEEE9, dark: 0x25314A)
    static let systemScreen = NinaHex(light: 0xF2F2F7, dark: 0x000000)
    static let systemCard = NinaHex(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let systemInner = NinaHex(light: 0xF2F2F7, dark: 0x2C2C2E)
    /// A field's placeholder you can read (round 9, the log field): 5.07 : 1 on a white card, 4.73
    /// on the paper-white screen, 5.55 on the navy card. The system's placeholder grey stays near
    /// 1.3–2.4 : 1 on these surfaces, and a style on a prompt only dims it further.
    static let placeholder = NinaHex(light: 0x6E6E73, dark: 0x9A9AA3)

    // Icon tiles (Create, Settings): white symbol on a solid tile (food: the action fill)
    static let tileFood = NinaHex(light: 0x126B4D, dark: 0x16835F)
    static let tileWater = NinaHex(light: 0x0A7FB0, dark: 0x0A7FB0)
    static let tileBody = NinaHex(light: 0x4B48C6, dark: 0x5653D4)
    static let tileApp = NinaHex(light: 0x6E6E73, dark: 0x636366)
}

// MARK: - Colours

extension Color {
    /// An sRGB colour from 0xRRGGBB.
    init(hex: UInt32, opacity: Double = 1) {
        let parts = NinaHex.components(hex)
        self.init(.sRGB, red: parts.red, green: parts.green, blue: parts.blue, opacity: opacity)
    }

    /// A colour that follows the appearance: light, dark and Increase Contrast. The watch always
    /// takes the dark value.
    static func dynamic(light: UInt32, dark: UInt32, lightHC: UInt32? = nil, darkHC: UInt32? = nil) -> Color {
        dynamic(NinaHex(light: light, dark: dark, lightHC: lightHC, darkHC: darkHC))
    }

    /// A colour that follows the appearance, from a palette entry.
    static func dynamic(_ hex: NinaHex) -> Color {
        #if os(iOS)
        let color = UIColor(dynamicProvider: { (traits: UITraitCollection) -> UIColor in
            let value = hex.resolved(dark: traits.userInterfaceStyle == .dark,
                                     highContrast: traits.accessibilityContrast == .high)
            let parts = NinaHex.components(value.hex)
            return UIColor(red: CGFloat(parts.red), green: CGFloat(parts.green), blue: CGFloat(parts.blue),
                           alpha: CGFloat(value.alpha))
        })
        return Color(uiColor: color)
        #elseif os(macOS)
        let color = NSColor(name: nil, dynamicProvider: { (appearance: NSAppearance) -> NSColor in
            let names: [NSAppearance.Name] = [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]
            let match = appearance.bestMatch(from: names)
            let isDark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
            let isHighContrast = match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
            let value = hex.resolved(dark: isDark, highContrast: isHighContrast)
            let parts = NinaHex.components(value.hex)
            return NSColor(srgbRed: CGFloat(parts.red), green: CGFloat(parts.green), blue: CGFloat(parts.blue),
                           alpha: CGFloat(value.alpha))
        })
        return Color(nsColor: color)
        #else
        let value = hex.resolved(dark: true, highContrast: false)
        return Color(hex: value.hex, opacity: value.alpha)
        #endif
    }
}

/// Nina's colours. Colour carries meaning (on track, outside the plan, body, a nutrient) and is
/// never alone: every state also has a symbol and a word (`NinaTone`).
enum NinaColor {
    // Brand
    /// Tint, links, selection, "on track", energy: emerald #126B4D light (6.49 : 1 on a card),
    /// #3DBE8C dark (6.59 : 1 on the navy card). White labels go on `actionFill`, never on the accent.
    static let accent = Color.dynamic(NinaPalette.accent)
    /// Accent text on an accent-tinted background (pills, the schedule day-type chip): Unison's
    /// accent text, #126B4D light, mint #8DDDC0 dark.
    static let accentInk = Color.dynamic(NinaPalette.accentInk)
    /// Fills that carry a white label: the prominent button, the manual day-type chip, done checks
    /// (#126B4D light, Unison's brand green #16835F dark).
    static let actionFill = Color.dynamic(NinaPalette.actionFill)
    /// Brand surfaces only: widget and watch backgrounds, the tour welcome, the celebration card
    /// (the icon's emerald backdrop).
    static let forest = Color.dynamic(NinaPalette.forest)
    static let forestDeep = Color.dynamic(NinaPalette.forestDeep)
    /// Text and the ring on `forest`.
    static let lime = Color.dynamic(NinaPalette.lime)
    /// The calorie ring's arc runs from `ringStart` to `ringEnd` (leaf green → emerald light, the
    /// buddy's pear → emerald dark).
    static let ringStart = Color.dynamic(NinaPalette.ringStart)
    static let ringEnd = Color.dynamic(NinaPalette.ringEnd)
    /// Ring and meter tracks (accent 14 % / 18 %, more with Increase Contrast).
    static let ringTrack = Color.dynamic(NinaPalette.ringTrack)
    /// Planned food: the ring's beads and the meters' ghost part.
    static let planned = Color.dynamic(NinaPalette.planned)
    static let ringColors: [Color] = [ringStart, ringEnd]
    /// The forest background of widgets, the watch and celebrations (top leading → bottom trailing).
    static let forestGradient = LinearGradient(colors: [forest, forestDeep], startPoint: .topLeading, endPoint: .bottomTrailing)

    // States
    /// Over target, pace outside the plan: warm, never red.
    static let outside = Color.dynamic(NinaPalette.outside)
    static let outsideInk = Color.dynamic(NinaPalette.outsideInk)
    /// Under target in charts: a calm slate, not a warning.
    static let under = Color.dynamic(NinaPalette.under)
    static let underInk = Color.dynamic(NinaPalette.underInk)
    /// Only for data not saved, sync broken, a destructive action.
    static let alert = Color.dynamic(NinaPalette.alert)
    static let alertInk = Color.dynamic(NinaPalette.alertInk)
    /// The coach's body domain: weigh-in, tape, body fat, photos, phases, chart events.
    static let body = Color.dynamic(NinaPalette.body)
    static let bodyInk = Color.dynamic(NinaPalette.bodyInk)
    /// The favourite star ★ everywhere (rows, badges, Food detail, the Favorite swipe action).
    static let favorite = Color.dynamic(NinaPalette.favorite)
    static let neutral = Color.secondary
    static let neutralInk = Color.primary.opacity(0.8)

    // Nutrients (also through `NutrientStyle.color(_:)` / `.ink(_:)`)
    static let protein = Color.dynamic(NinaPalette.protein)
    static let proteinInk = Color.dynamic(NinaPalette.proteinInk)
    static let carbs = Color.dynamic(NinaPalette.carbs)
    static let carbsInk = Color.dynamic(NinaPalette.carbsInk)
    static let fat = Color.dynamic(NinaPalette.fat)
    static let fatInk = Color.dynamic(NinaPalette.fatInk)
    static let fiber = Color.dynamic(NinaPalette.fiber)
    static let fiberInk = Color.dynamic(NinaPalette.fiberInk)
    static let sugar = Color.dynamic(NinaPalette.sugar)
    static let sugarInk = Color.dynamic(NinaPalette.sugarInk)
    static let saturatedFat = Color.dynamic(NinaPalette.saturatedFat)
    static let saturatedFatInk = Color.dynamic(NinaPalette.saturatedFatInk)
    static let salt = Color.dynamic(NinaPalette.salt)
    static let saltInk = Color.dynamic(NinaPalette.saltInk)
    static let water = Color.dynamic(NinaPalette.water)
    static let waterInk = Color.dynamic(NinaPalette.waterInk)
    static let alcohol = Color.dynamic(NinaPalette.alcohol)
    static let caffeine = Color.dynamic(NinaPalette.caffeine)

    // Surfaces: Unison paper white / navy on iPhone and iPad (Lists and Forms take them through
    // `.ninaListSurface()` / `.ninaRowSurface()`), the system's window and control colours on the
    // Mac, black on the watch.
    /// The screen behind cards: Unison paper white / navy on iPhone and iPad (every List and Form
    /// shows it through `.ninaListSurface()`), the window on the Mac, black on the watch.
    static let screen: Color = {
        #if os(iOS)
        Color.dynamic(NinaPalette.screen)
        #elseif os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color.black
        #endif
    }()

    /// A content card or list row (`.ninaRowSurface()`): white / navy on iPhone and iPad.
    static let card: Color = {
        #if os(iOS)
        Color.dynamic(NinaPalette.card)
        #elseif os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(hex: NinaPalette.systemCard.dark)
        #endif
    }()

    /// An element inside a card (tile, inner panel, a meal card in a row).
    static let inner: Color = {
        #if os(iOS)
        Color.dynamic(NinaPalette.inner)
        #else
        Color.dynamic(NinaPalette.systemInner)
        #endif
    }()

    /// Placeholder text drawn over an empty field (the log field's "Food, a meal, or tell Nina"):
    /// #6E6E73 / #9A9AA3 on iPhone and iPad, the system's placeholder colour on the Mac.
    static let placeholder: Color = {
        #if os(macOS)
        Color(nsColor: .placeholderTextColor)
        #else
        Color.dynamic(NinaPalette.placeholder)
        #endif
    }()

    // Icon tiles (Create, Settings): four hues only.
    static let tileFood = Color.dynamic(NinaPalette.tileFood)
    static let tileWater = Color.dynamic(NinaPalette.tileWater)
    static let tileBody = Color.dynamic(NinaPalette.tileBody)
    static let tileApp = Color.dynamic(NinaPalette.tileApp)

    /// The opacity of a tinted pill's background: 14 % light, 22 % dark.
    static func tintOpacity(_ scheme: ColorScheme) -> Double {
        scheme == .dark ? 0.22 : 0.14
    }

    /// Tracks and separators get 10 % more opacity with Increase Contrast.
    static func trackOpacity(_ base: Double, contrast: ColorSchemeContrast) -> Double {
        contrast == .increased ? base + 0.1 : base
    }
}

/// The four hues of icon tiles (Create, Settings): food (accent), water, body, and app/data (grey).
enum NinaTileHue: String, CaseIterable, Identifiable, Sendable {
    case food, water, body, app

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .food: NinaColor.tileFood
        case .water: NinaColor.tileWater
        case .body: NinaColor.tileBody
        case .app: NinaColor.tileApp
        }
    }
}

/// A state: a fill, a text colour (ink), a symbol and a word. Colour is never alone.
enum NinaTone: String, CaseIterable, Identifiable, Sendable {
    /// Within the corridor or target.
    case onTrack
    /// Over target, slower or faster than planned: warm, not red.
    case outside
    /// Under target (charts): neutral slate.
    case under
    /// Data not saved, sync broken, a destructive action.
    case alert
    /// The body domain (weigh-in, tape, phases).
    case body
    /// Gathering data, planned, done.
    case neutral

    var id: String { rawValue }

    /// Fills: bars, dots, chart marks, the tinted background (with `NinaColor.tintOpacity`).
    var fill: Color {
        switch self {
        case .onTrack: NinaColor.accent
        case .outside: NinaColor.outside
        case .under: NinaColor.under
        case .alert: NinaColor.alert
        case .body: NinaColor.body
        case .neutral: NinaColor.neutral
        }
    }

    /// Text in this tone, on a card or on its own tinted background.
    var ink: Color {
        switch self {
        case .onTrack: NinaColor.accentInk
        case .outside: NinaColor.outsideInk
        case .under: NinaColor.underInk
        case .alert: NinaColor.alertInk
        case .body: NinaColor.bodyInk
        case .neutral: NinaColor.neutralInk
        }
    }

    /// The symbol that says the state without colour. For `outside` going down, use
    /// "arrow.down.right" (StatusPill's `symbol:`).
    var symbol: String {
        switch self {
        case .onTrack: "checkmark.circle.fill"
        case .outside: "arrow.up.right"
        case .under: "arrow.down"
        case .alert: "exclamationmark.triangle.fill"
        case .body: "figure"
        case .neutral: "hourglass"
        }
    }

    /// The gallery's name for it.
    var title: String {
        switch self {
        case .onTrack: "On track"
        case .outside: "Outside the plan"
        case .under: "Under"
        case .alert: "Alert"
        case .body: "Body"
        case .neutral: "Neutral"
        }
    }
}

// MARK: - Type

/// The type scale. Words in SF Pro, numbers in SF Pro Rounded with monospaced digits; everything
/// follows Dynamic Type. A number and its unit: `MetricText` (App) or
/// `Text("\(Text(value).font(NinaFont.metricL))\(Text(" kg").font(NinaFont.unit).foregroundStyle(.secondary))")`.
/// No .caption/.caption2 for anything a person reads to decide; `.bold` is the heaviest weight.
enum NinaFont {
    /// The hero number (kcal left in the ring), scaled with `@ScaledMetric(relativeTo: .largeTitle)`.
    static let heroSize: CGFloat = 44
    /// Number entry (weigh-in, tape, amounts, goals).
    static let entrySize: CGFloat = 52

    /// 44 pt rounded bold: pass a `@ScaledMetric(relativeTo: .largeTitle) var size = NinaFont.heroSize`,
    /// or use `.ninaHeroFont()`.
    static func hero(_ size: CGFloat = NinaFont.heroSize) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    /// 52 pt rounded semibold, or `.ninaEntryFont()`.
    static func entry(_ size: CGFloat = NinaFont.entrySize) -> Font {
        .system(size: size, weight: .semibold, design: .rounded).monospacedDigit()
    }

    /// 28: 7-day average, Food detail kcal, Total, the check-in verdict number.
    static let metricL = Font.system(.title, design: .rounded, weight: .semibold).monospacedDigit()
    /// 20: Eaten / Goal, card stats, the week strip's selected day.
    static let metricM = Font.system(.title3, design: .rounded, weight: .semibold).monospacedDigit()
    /// 17: macro meter values, entry-row kcal, list values.
    static let metricS = Font.system(.headline, design: .rounded, weight: .semibold).monospacedDigit()
    /// 15: numbers in pills, chart callouts, "P 34 · C 0 · F 19".
    static let metricXS = Font.system(.subheadline, design: .rounded, weight: .medium).monospacedDigit()
    /// 13: "kcal", "kg", "/125 g" after a number (with `.secondary`).
    static let unit = Font.footnote.weight(.medium)
    /// 17 semibold: card headers, meal names.
    static let cardTitle = Font.headline
    /// 17: row titles.
    static let row = Font.body
    /// 15: row subtitles (with `.secondary`).
    static let rowDetail = Font.subheadline
    /// 13 semibold: small labels over numbers ("Eaten", "Protein"), with `.secondary`.
    static let label = Font.footnote.weight(.semibold)
    /// 13: footers and notes – the smallest size for secondary text.
    static let note = Font.footnote
    /// 11 semibold: weekday letters in the week strip and chart axes only.
    static let micro = Font.caption2.weight(.semibold)
    /// 15 semibold: text in pills and chips.
    static let pill = Font.subheadline.weight(.semibold)
}

/// The hero number's font, scaled with the text size (relative to Large Title).
struct NinaHeroFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = NinaFont.heroSize

    func body(content: Content) -> some View {
        content.font(NinaFont.hero(size))
    }
}

/// The number-entry font, scaled with the text size (relative to Large Title).
struct NinaEntryFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = NinaFont.entrySize

    func body(content: Content) -> some View {
        content.font(NinaFont.entry(size))
    }
}

extension View {
    /// `NinaFont.hero` at the current text size.
    func ninaHeroFont() -> some View {
        modifier(NinaHeroFont())
    }

    /// `NinaFont.entry` at the current text size.
    func ninaEntryFont() -> some View {
        modifier(NinaEntryFont())
    }
}

// MARK: - Spacing and radii

/// A 4-pt grid. Card padding `l` (hero `xl`), between cards `m`, between card groups `xxl`, inside a
/// card between rows `m`, label → number `xs`, icon → text `s` (6 in pills).
enum NinaSpace {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32
    static let huge: CGFloat = 40

    /// Pills and chips: 12 × 7 padding, at least 36 pt high (44 pt to tap).
    static let pillHorizontal: CGFloat = 12
    static let pillVertical: CGFloat = 7
    static let pillMinHeight: CGFloat = 36
    /// The smallest tap target on iPhone and iPad (28 on the Mac).
    static let hitTarget: CGFloat = 44
    /// Mac content widths (`readableWidth`): the diary and forms.
    static let diaryWidth: CGFloat = 840
    static let formWidth: CGFloat = 760
}

/// Corner radii, concentric: an element inside a card = card radius − padding.
enum NinaRadius {
    #if os(macOS)
    static let card: CGFloat = 12
    static let inner: CGFloat = 8
    #elseif os(watchOS)
    static let card: CGFloat = 18
    static let inner: CGFloat = 10
    #else
    /// The same corner as iOS 26 grouped list sections (check the gallery screenshot).
    static let card: CGFloat = 26
    static let inner: CGFloat = 14
    #endif
    /// 30 pt icon tiles (Create, Settings).
    static let tile: CGFloat = 8
    /// Chart callouts, small panels.
    static let callout: CGFloat = 10

    /// A food or category badge: 36 → 10, 54 → 15.
    static func badge(_ size: CGFloat) -> CGFloat {
        size * 0.28
    }
}

/// Food badges (round 7): the emoji tiles of foods, entries and saved meals grow with the text
/// size like the icon tiles, up to 1.6 × their size, so a 3-line name at the accessibility sizes
/// doesn't sit next to a tiny emoji. Scale `size` with `@ScaledMetric(relativeTo: .body)` and
/// draw `NinaBadge.side(size, scaled:)` (CategoryBadge and FoodBadge do).
enum NinaBadge {
    /// A food row's badge (Foods, the log sheet, Today's entries).
    static let row: CGFloat = 40
    /// The largest a badge grows: 1.6 × its size.
    static let maxScale: CGFloat = 1.6
    /// The emoji's point size against the tile's side.
    static let emojiRatio: CGFloat = 0.55
    /// A saved meal's or recipe's symbol on its tile.
    static let symbolRatio: CGFloat = 0.5

    /// The side to draw: the scaled size, at most `maxScale` × `size`.
    static func side(_ size: CGFloat, scaled: CGFloat) -> CGFloat {
        min(scaled, size * maxScale)
    }
}

// MARK: - Materials, glass and elevation

extension View {
    /// A `.regularMaterial` background that turns into the solid card colour with Reduce
    /// Transparency (Nina's own capsules; system glass adapts by itself).
    func ninaMaterial<S: Shape>(in shape: S) -> some View {
        modifier(NinaMaterialBackground(shape: shape))
    }

    /// Liquid Glass for a control that floats over scrolling content (iOS and Mac), a material on
    /// the watch. Never tinted for decoration; never glass on glass; several side by side go into
    /// a `GlassEffectContainer`.
    @ViewBuilder
    func ninaGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        #if os(iOS) || os(macOS)
        glassEffect(interactive ? Glass.regular.interactive() : Glass.regular, in: shape)
        #else
        background(.ultraThinMaterial, in: shape)
        #endif
    }

    /// A tinted background: the tint at 14 % (light) or 22 % (dark). Text on it goes in the ink.
    func ninaTinted<S: Shape>(_ tint: Color, in shape: S) -> some View {
        modifier(NinaTintedBackground(tint: tint, shape: shape))
    }

    /// The lift of something being dragged (an entry, a photo): scale 1.02 and a soft shadow.
    func ninaDragLift(_ isActive: Bool) -> some View {
        modifier(NinaDragLift(isActive: isActive))
    }
}

struct NinaMaterialBackground<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(NinaColor.card, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }
}

struct NinaTintedBackground<S: Shape>: ViewModifier {
    let tint: Color
    let shape: S
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background(tint.opacity(NinaColor.tintOpacity(colorScheme)), in: shape)
    }
}

struct NinaDragLift: ViewModifier {
    let isActive: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let opacity: Double = isActive ? (colorScheme == .dark ? 0.5 : 0.14) : 0
        return content
            .scaleEffect(isActive ? 1.02 : 1)
            .shadow(color: Color.black.opacity(opacity), radius: 16, x: 0, y: 8)
    }
}

// MARK: - Motion

/// Motion tokens. Nothing longer than 0.6 s except the one celebration ring (1 s); nothing loops;
/// with Reduce Motion everything becomes a short cross-fade (`calm`).
enum NinaMotion {
    /// State changes, chips, menus, toasts.
    static let snappy = Animation.snappy(duration: 0.3)
    /// Ticks, pills, things arriving.
    static let settle = Animation.spring(duration: 0.45, bounce: 0.2)
    /// Rings, bars, meters, gauges.
    static let fill = Animation.smooth(duration: 0.6)
    /// The Reduce Motion replacement.
    static let calm = Animation.easeInOut(duration: 0.2)
    /// The celebration card's ring (the only motion longer than 0.6 s).
    static let celebrate = Animation.smooth(duration: 1.0)
    /// A finger going down on something tappable (`NinaPressStyle`): quick, no bounce.
    static let press = Animation.snappy(duration: 0.16)
    /// Letting go: a short spring with a little bounce, so the tap lands.
    static let release = Animation.spring(duration: 0.35, bounce: 0.35)

    /// The animation to use, or `calm` with Reduce Motion on.
    static func pick(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? calm : animation
    }

    /// `withAnimation`, honouring Reduce Motion: `NinaMotion.animate(.settle, reduceMotion: reduceMotion) { … }`.
    static func animate<Result>(_ animation: Animation, reduceMotion: Bool, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(pick(animation, reduceMotion: reduceMotion), body)
    }
}

/// `.animation(_:value:)` that turns into `calm` with Reduce Motion.
struct NinaAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(NinaMotion.pick(animation, reduceMotion: reduceMotion), value: value)
    }
}

extension View {
    /// `.animation(animation, value: value)`, or a short cross-fade with Reduce Motion.
    func ninaAnimation<Value: Equatable>(_ animation: Animation, value: Value) -> some View {
        modifier(NinaAnimation(animation: animation, value: value))
    }
}

// MARK: - Haptics

/// The haptic vocabulary (`.sensoryFeedback(NinaHaptic.tick, trigger: …)`). On the watch,
/// `sensoryFeedback` plays the matching WatchKit haptic.
enum NinaHaptic {
    /// Something logged, a check ticked, a weigh-in saved, a check-in applied, all checks done.
    static let success = SensoryFeedback.success
    /// A day, a chart value, a day type picked.
    static let selection = SensoryFeedback.selection
    /// − / +
    static let increase = SensoryFeedback.increase
    static let decrease = SensoryFeedback.decrease
    /// A glass of water.
    static let water = SensoryFeedback.impact(weight: .light)
    /// Undo.
    static let undo = SensoryFeedback.impact(flexibility: .soft)
    /// A number out of range.
    static let warning = SensoryFeedback.warning
}
