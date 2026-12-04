import SwiftUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

// The AI package's parts: a photo or note row (thumbnail, kind, note), the thumbnail, the words,
// and the camera, file panels and save panel as modifiers (so the screen's body stays small).

/// One photo or note: its thumbnail (or a note icon), its kind as a menu, its note.
struct AIPackageItemRow: View {
    let item: AIPackageItem
    let thumbnail: URL?
    let onKind: (AIPackageKind) -> Void
    let onNote: (String) -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AIPackageThumbnail(item: item, url: thumbnail)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                kindPicker
                TextField("Note", text: noteBinding, prompt: Text("What is it? Amounts?"), axis: .vertical)
                    .lineLimit(1...5)
                    .font(.callout)
            }
            #if os(macOS)
            Button("Remove", systemImage: "minus.circle", action: onRemove)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Remove")
            #endif
        }
        .padding(.vertical, 2)
    }

    private var kindPicker: some View {
        Picker("Kind", selection: kindBinding) {
            ForEach(AIPackageKind.allCases) { kind in
                Label(kind.title, systemImage: AIPackageText.symbol(kind)).tag(kind)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
    }

    private var kindBinding: Binding<AIPackageKind> {
        Binding(get: { item.kind }, set: { kind in onKind(kind) })
    }

    private var noteBinding: Binding<String> {
        Binding(get: { item.note }, set: { text in onNote(text) })
    }
}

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
    static let aiPackage = "The easiest way to get your foods in: take photos of labels, foods and recipes, add notes about the meals "
        + "you eat again and again, and send the package to any AI. It answers with one file that Nina imports in one go, "
        + "with a preview and one Undo."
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

    static let addTitle = "Photos and notes"
    static let addInfo = "Take or choose photos of nutrition labels, packages, foods and recipes, or add a note like \u{201C}every day: 50 g oats, 150 g Greek yoghurt, 1 banana\u{201D}. The kind tells the AI what to make of each one; a usual meal becomes a saved meal with these amounts, which you can change whenever you log it."
    static let downloadInfoTitle = "The AI package"
    static let downloadInfo = "One zip: your photos and notes, a README that tells the AI exactly what to do, and what Nina already has – your foods, meals & recipes, goals and the built-in foods – so the AI reuses their names instead of making duplicates. Send it with the message to ChatGPT or any AI that reads zip files."
    static let importInfoTitle = "Import the answer"
    static let importInfo = "The AI answers with one CSV file: new foods, then saved meals and recipes. You see a preview first – nothing changes until you import, and one Undo takes it all back. Foods Nina already knows get Nina's values."
    static let empty = "Nothing here yet. Start with a photo of a nutrition label, or a note like \u{201C}every day: 50 g oats, 150 g Greek yoghurt, 1 banana\u{201D}."

    @MainActor
    static var addFooter: String {
        "Photos are made smaller and lose their location and camera details. Everything here stays on this \(device) – not synced, not in backups – until you remove it."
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
