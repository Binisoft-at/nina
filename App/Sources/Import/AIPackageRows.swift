import SwiftUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

// The AI package's parts: the thumbnail, the words, and the camera, file panels and save panel as
// modifiers (so the screen's body stays small). The timeline, the grid's tiles and the edit sheet
// are in AIPackageTimeline.swift.

/// A photo's thumbnail, read and decoded off the main thread; a note icon for a note.
struct AIPackageThumbnail: View {
    let item: AIPackageItem
    let url: URL?
    @State private var bitmap: BodyPhotoBitmap?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.secondary.opacity(0.12))
            if let bitmap {
                Image(decorative: bitmap.image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else if !item.hasPhoto {
                Image(systemName: "note.text")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .clipShape(.rect(cornerRadius: 10, style: .continuous))
        .task(id: item.id) { await load() }
        .accessibilityLabel(item.hasPhoto ? "\(item.kind.title) photo" : "Note")
    }

    private func load() async {
        guard item.hasPhoto, let url else { return }
        let key = "aipackage-" + item.id.uuidString
        if let cached = BodyPhotoImages.cache.object(forKey: key as NSString) {
            bitmap = cached
            return
        }
        guard let data = await BodyPhotoImages.read(url) else { return }
        bitmap = await BodyPhotoImages.bitmap(data, key: key, maxPixels: AIPackage.thumbnailPixels)
    }
}

/// The answer read in for the import preview (a file, a paste or a drop).
struct AIPackageAnswer: Identifiable {
    let id = UUID()
    let file: ImportLoadedFile
}

/// Which files the file panel offers: images for the package, or the AI's answer.
enum AIPackageFilePick: Equatable {
    case images, answer

    var types: [UTType] {
        switch self {
        case .images: [.image]
        case .answer: [.commaSeparatedText, .plainText, .text, .tabSeparatedText]
        }
    }
}

/// The file panel (images, or the answer) and the Mac's save panel for the zip.
struct AIPackageFilePanels: ViewModifier {
    @Binding var showsFiles: Bool
    let pick: AIPackageFilePick
    let onPicked: (Result<[URL], Error>) -> Void
    @Binding var document: AIPackageZipDocument?
    let documentName: String
    let onSaved: (Result<URL, Error>) -> Void

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $showsFiles, allowedContentTypes: pick.types, allowsMultipleSelection: pick == .images) { result in
                onPicked(result)
            }
            .fileExporter(isPresented: isSaving, document: document, contentType: .zip, defaultFilename: documentName) { result in
                onSaved(result)
            }
    }

    private var isSaving: Binding<Bool> {
        Binding(get: { document != nil }, set: { if !$0 { document = nil } })
    }
}

/// The camera (iPhone, iPad), full screen: photo after photo until ✕; nothing on the Mac.
struct AIPackageCameraPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let taken: Int
    let onPhoto: (Data) -> Void

    func body(content: Content) -> some View {
        #if os(iOS)
        content.fullScreenCover(isPresented: $isPresented) {
            BodyPhotoCameraView(title: title, ghost: nil, onPhoto: onPhoto, onCancel: { isPresented = false })
        }
        #else
        content
        #endif
    }

    private var title: String {
        taken == 0 ? "AI Package" : (taken == 1 ? "1 Photo Added" : "\(taken) Photos Added")
    }
}

extension ImportInfo {
    static let aiPackageTitle = "AI package"
    static let aiPackage = "The easiest way to get your foods in – and to have your days planned: ask for what you need (\u{201C}Plan "
        + "the next 3 days\u{201D}), add photos of labels, foods and recipes or notes about the meals you eat again and again, "
        + "and send the package to any AI. It answers with one file that Nina imports in one go, with a preview and one Undo – "
        + "it only adds what is missing."

    // Round 8: diary rows against what their days already have (`DiaryImportMerge`).
    static let diaryPreview = "Each day lists what Import adds: new adds an entry, update changes only what the file changed "
        + "(a row with an id from Nina's export). A row with the same food and amount in the same meal as an entry you have "
        + "is already there and isn't added twice. Rows on a day ahead come in planned unless they say eaten. Orange text "
        + "says what can't be used as written."
    static let diaryAddOnlyPreview = "Each day lists what Import adds. Nothing you logged changes or goes away: a row with the "
        + "same food and amount in the same meal as one of your entries is already there and isn't added twice, and a row "
        + "that would change an entry is left out. Rows on a day ahead come in planned unless they say eaten. Orange text "
        + "says what can't be used as written."
    static let addOnlyTitle = "Only adds"
    static let addOnly = "An answer to your AI Package adds new foods, meals and recipes (one of yours changes only when the "
        + "AI wrote new values for it – the preview says so) and the diary entries your days are missing. Diary entries you "
        + "logged are never changed or removed, and what is already there isn't added twice. One Undo takes the whole import back."
}

/// Words and symbols of the AI package.
enum AIPackageText {
    static func symbol(_ kind: AIPackageKind) -> String {
        switch kind {
        case .food: "carrot"
        case .label: "list.bullet.rectangle.portrait"
        case .recipe: "book.closed"
        case .meal: "fork.knife"
        }
    }

    @MainActor
    static var device: String {
        #if os(macOS)
        "Mac"
        #else
        PlatformInfo.isPhone ? "iPhone" : "iPad"
        #endif
    }

    static let addTitle = "Ask and add"
    static let addInfo = "Tell the AI what to do – fill today's missing meals, plan tomorrow or the next days, or log what you ate – and pick the days. Add photos of nutrition labels, packages, foods and recipes, or a note like \u{201C}every day: 50 g oats, 150 g Greek yoghurt, 1 banana\u{201D}: the kind tells the AI what to make of each one; a usual meal becomes a saved meal with these amounts, which you can change whenever you log it. A request, photos or both."
    static let requestTitle = "Your request"
    static let requestInfo = "Write what you want in your own words – \u{201C}Plan the next 3 days, high protein, no fish\u{201D} – or tap a suggestion. The days below go into the package: each day's goals and day type, everything you logged or planned and your water. The AI answers with entries for exactly those days and only adds what is missing – Nina never changes or removes what you logged. Days ahead come in planned. Past days work too, for \u{201C}log what I ate\u{201D}. Your words stay on this device until you send the package."
    static let requestPlaceholder = "For example: plan the next 3 days, high protein, no fish"
    static let requestFooter = "These days go into the package with their goals and what you logged. The AI only adds what is missing."
    static let downloadInfoTitle = "The AI package"
    static let downloadInfo = "One zip: your request with its days (goals, day type, everything logged or planned, water), your photos and notes, a README that tells the AI exactly what to do, and what Nina already has – your foods, meals & recipes, goals and the built-in foods – so the AI reuses their names instead of making duplicates. Nothing read from Apple Health goes in. Send it with the message to ChatGPT or any AI that reads zip files."
    static let importInfoTitle = "Import the answer"
    static let importInfo = "The AI answers with one CSV file: new foods, saved meals and recipes, then the entries your days are missing. You see a preview first, day by day – nothing changes until you import, entries you logged are never changed, and one Undo takes it all back. Foods Nina already knows get Nina's values."
    static let empty = "No photos or notes yet – a request alone is fine. Or start with a photo of a nutrition label, or a note like \u{201C}every day: 50 g oats, 150 g Greek yoghurt, 1 banana\u{201D}."

    @MainActor
    static var addFooter: String {
        "Photos keep their full quality; only their location and camera details are left out. Everything here stays on this \(device) – not synced, not in backups – until you remove it."
    }

    static var downloadFooter: String {
        #if os(macOS)
        "Save the zip, then attach it in ChatGPT or any AI that reads zip files and paste the message with it."
        #else
        "Send the zip with the message to ChatGPT, or save it to Files and attach it there. Copy the message if your AI app only takes the file."
        #endif
    }

    static var importFooter: String {
        #if os(macOS)
        "Choose the file the AI made (nina-import.csv) or drop it on this window – or copy the AI's answer and click Paste. You see a preview first."
        #else
        "Choose the file the AI made (nina-import.csv), or share it to Nina – or copy the AI's answer and tap Paste. You see a preview first."
        #endif
    }
}
