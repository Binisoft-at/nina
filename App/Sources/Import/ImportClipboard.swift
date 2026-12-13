import SwiftUI
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Text on the clipboard that is one of Nina's files (`ClipboardImport`): when Nina comes to the
/// front with one, Import CSV opens with its preview (`AppModel.checkClipboardForImport`).
///
/// - The clipboard is read only when it changed since Nina last looked and holds plain text (no
///   link, no image), and never for Nina's own copies (prompts, exports: `copy`).
/// - Each text is offered once (its fingerprint is kept, not the text).
/// - "Check the Clipboard When Nina Opens" (this device, on unless turned off) stops it.
/// - iPhone and iPad ask "Allow Paste?" when the text came from another app, unless Settings →
///   Apps → Nina → Paste from Other Apps is set to Allow (docs/IMPORT.md).
@MainActor
enum ImportClipboard {
    /// Device-only setting (UserDefaults): on unless turned off.
    static let checkKey = "nina.clipboard.checkImports"
    /// The fingerprint of the last text offered, or copied by Nina.
    static let offeredKey = "nina.clipboard.offered"
    /// The clipboard's change count when Nina last looked (this run only).
    private static var seenChange: Int?

    static var isOn: Bool {
        UserDefaults.standard.object(forKey: checkKey) as? Bool ?? true
    }

    /// Counts every change to the clipboard; reading it never asks to paste.
    static var changeCount: Int {
        #if os(iOS)
        UIPasteboard.general.changeCount
        #elseif os(macOS)
        NSPasteboard.general.changeCount
        #else
        0
        #endif
    }

    /// Plain text without a link or an image (a copied web address or photo is never read). Only
    /// looks at the kinds of content, which never asks to paste.
    static var holdsPlainText: Bool {
        #if os(iOS)
        let board = UIPasteboard.general
        return board.hasStrings && !board.hasURLs && !board.hasImages
        #elseif os(macOS)
        let board = NSPasteboard.general
        return board.availableType(from: [.string]) != nil && board.availableType(from: [.URL, .fileURL, .tiff, .png]) == nil
        #else
        return false
        #endif
    }

    /// Nina's own copy (a prompt, an export): copied, and never offered back as an import.
    static func copy(_ text: String) {
        Clipboard.copy(text)
        seenChange = changeCount
        UserDefaults.standard.set(ClipboardImport.fingerprint(text), forKey: offeredKey)
    }

    /// A clipboard text that is one of Nina's files.
    struct Offer {
        let file: ImportLoadedFile
        let fingerprint: String
        let found: ClipboardImport.Found
    }

    /// The clipboard's text when it changed since Nina last looked, is one of Nina's files and
    /// wasn't offered before; nil otherwise. Checked off the main thread. `offered` marks it shown.
    static func newImport() async -> Offer? {
        guard isOn else { return nil }
        let change = changeCount
        guard change != seenChange else { return nil }
        seenChange = change
        guard holdsPlainText, let text = Clipboard.string, !text.isEmpty else { return nil }
        let before = UserDefaults.standard.string(forKey: offeredKey)
        let result = await Task.detached(priority: .userInitiated) { () -> (fingerprint: String, found: ClipboardImport.Found?) in
            (ClipboardImport.fingerprint(text), ClipboardImport.find(text))
        }.value
        guard result.fingerprint != before, let found = result.found else { return nil }
        return Offer(file: ImportLoadedFile(name: "Clipboard", text: text, rows: found.rows), fingerprint: result.fingerprint,
                     found: found)
    }

    /// Screenshots (`-DemoScreen quickimport`): two made-up foods as an AI would hand them over.
    static var demoText: String {
        FoodCSV.export([
            (key: "", draft: FoodDraft(name: "Oat & berry bar", nameDE: "Hafer-Beeren-Riegel", brand: "Example", category: .snacks,
                                       nutrients: NutrientValues([.energy: 398, .protein: 9.5, .carbs: 58, .fat: 13, .fiber: 7, .sugar: 21]),
                                       servings: [Serving(en: "bar", amount: 40)])),
            (key: "", draft: FoodDraft(name: "Skyr vanilla", nameDE: "Skyr Vanille", brand: "Example", category: .dairy,
                                       nutrients: NutrientValues([.energy: 76, .protein: 10, .carbs: 7.6, .fat: 0.2, .sugar: 7.2]),
                                       servings: [Serving(en: "cup", amount: 150)])),
        ])
    }

    /// The offer was shown: the same text isn't offered again.
    static func offered(_ offer: Offer) {
        UserDefaults.standard.set(offer.fingerprint, forKey: offeredKey)
        // The formats and the number of rows only, never the text (the log is copied for support).
        AppLog.info("Clipboard import offered: \(offer.found.kinds.map(\.rawValue).joined(separator: "+")), "
                    + "\(offer.found.rows) rows", category: "import")
    }
}
