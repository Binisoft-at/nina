import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

/// Writing a testing note: the words, Nina's screen as it was (added on its own, removable), more
/// pictures or a screen recording from Photos (the Mac: from Files), and where it happened.
struct TestingNoteEditor: View {
    let store: TestingNotesStore
    let onAllNotes: (() -> Void)?
    let done: () -> Void

    @State private var note: TestingNote
    private let isNew: Bool
    @State private var pendingScreens: [Data]
    /// Files added in this editor (removed again on Cancel).
    @State private var added: [TestingAttachment] = []
    @State private var picks: [PhotosPickerItem] = []
    @State private var importsFiles = false
    @State private var problem: String?
    @FocusState private var typing: Bool

    init(draft: TestingDraft, store: TestingNotesStore, onAllNotes: (() -> Void)? = nil, done: @escaping () -> Void) {
        self.store = store
        self.onAllNotes = onAllNotes
        self.done = done
        _note = State(initialValue: draft.note)
        _pendingScreens = State(initialValue: draft.screens)
        isNew = draft.isNew
    }

    private var isFull: Bool { note.attachments.count >= TestingNotebook.maxAttachments }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What did you notice? What should change?", text: $note.text, axis: .vertical)
                        .lineLimit(4...14)
                        .focused($typing)
                        .accessibilityLabel("Note")
                } footer: {
                    Text(isNew ? "Write it as you'd tell Claude. Nina adds where you were." : note.context.summary)
                }
                .ninaRowSurface()

                Section {
                    if !note.attachments.isEmpty || store.working > 0 {
                        attachmentStrip
                    }
                    addButtons
                    if let problem {
                        Text(problem)
                            .font(NinaFont.note)
                            .foregroundStyle(NinaColor.alertInk)
                    }
                } header: {
                    Text("Screenshots and videos")
                } footer: {
                    Text("Pictures are kept without location. Notes stay on this device until you send them.")
                }
                .ninaRowSurface()

                Section("Where") {
                    LabeledContent("Screen", value: note.context.screen)
                    if let day = note.context.day { LabeledContent("Day", value: day) }
                    LabeledContent("Build", value: note.context.app)
                    LabeledContent("Device", value: "\(note.context.device) · \(note.context.system)")
                }
                .font(NinaFont.rowDetail)
                .ninaRowSurface()

                if let onAllNotes {
                    Section {
                        Button {
                            onAllNotes()
                        } label: {
                            Label("All Testing Notes (\(store.waiting.count) waiting)", systemImage: "list.bullet")
                        }
                    }
                    .ninaRowSurface()
                }
            }
            .ninaListSurface()
            .navigationTitle(isNew ? "Testing Note" : "Edit Note")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        store.discard(added)
                        done()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .ninaConfirmTint()
                        .disabled(note.isEmpty || store.working > 0)
                }
            }
            .task { await addPendingScreens() }
            .onChange(of: picks) { _, items in
                guard !items.isEmpty else { return }
                picks = []
                Task { await addPicked(items) }
            }
            #if os(macOS)
            .fileImporter(isPresented: $importsFiles, allowedContentTypes: [.image, .movie], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { Task { await addFiles(urls) } }
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 520)
        #endif
    }

    private var attachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: NinaSpace.s) {
                ForEach(note.attachments) { attachment in
                    TestingThumbnail(attachment: attachment, store: store, side: 92)
                        .overlay(alignment: .topTrailing) {
                            Button {
                                remove(attachment)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, .black.opacity(0.55)) // design-lint: allow remove badge on a picture
                                    .font(.title3)
                                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget, alignment: .topTrailing)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(attachment.kind.title.lowercased())")
                        }
                }
                if store.working > 0 {
                    ProgressView()
                        .frame(width: 92, height: 92)
                }
            }
            .padding(.vertical, NinaSpace.xs)
        }
    }

    @ViewBuilder
    private var addButtons: some View {
        #if os(iOS)
        PhotosPicker(selection: $picks, maxSelectionCount: max(1, TestingNotebook.maxAttachments - note.attachments.count),
                     matching: .any(of: [.images, .screenRecordings, .videos])) {
            Label("Add from Photos", systemImage: "photo.on.rectangle")
        }
        .disabled(isFull)
        #else
        Button {
            importsFiles = true
        } label: {
            Label("Add Pictures or Videos…", systemImage: "photo.on.rectangle")
        }
        .disabled(isFull)
        PhotosPicker(selection: $picks, maxSelectionCount: max(1, TestingNotebook.maxAttachments - note.attachments.count),
                     matching: .any(of: [.images, .videos])) {
            Label("Add from Photos", systemImage: "photo")
        }
        .disabled(isFull)
        #endif
    }

    // MARK: Changes

    private func save() {
        store.save(note)
        store.editingFiles.subtract(note.attachments.flatMap { [$0.fileName, $0.thumbnailName] })
        done()
    }

    private func remove(_ attachment: TestingAttachment) {
        note.attachments.removeAll { $0.id == attachment.id }
        if added.contains(where: { $0.id == attachment.id }) {
            store.discard([attachment])
            added.removeAll { $0.id == attachment.id }
        }
    }

    private func append(_ attachment: TestingAttachment) {
        guard !isFull else { return }
        note.attachments.append(attachment)
        added.append(attachment)
    }

    private func addPendingScreens() async {
        let screens = pendingScreens
        pendingScreens = []
        for screen in screens {
            if let attachment = await store.addScreen(screen) { append(attachment) }
        }
        if isNew && !store.isDemo { typing = true }
    }

    private func addPicked(_ items: [PhotosPickerItem]) async {
        problem = nil
        for item in items {
            let isMovie = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            if isMovie {
                guard let movie = try? await item.loadTransferable(type: TestingPickedMovie.self) else {
                    problem = "A video couldn't be read."
                    continue
                }
                await addVideo(movie.url)
                try? FileManager.default.removeItem(at: movie.url)
            } else if let data = try? await item.loadTransferable(type: Data.self), let attachment = await store.addPicture(data) {
                append(attachment)
            } else {
                problem = "A picture couldn't be read."
            }
        }
    }

    private func addVideo(_ url: URL) async {
        switch await store.addVideo(from: url) {
        case .success(let attachment): append(attachment)
        case .failure(.tooLarge): problem = "That video is over 300 MB – a shorter one fits."
        case .failure(.unreadable): problem = "A video couldn't be read."
        }
    }

    #if os(macOS)
    private func addFiles(_ urls: [URL]) async {
        problem = nil
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let type = (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType) ?? .data
            if type.conforms(to: .movie) {
                await addVideo(url)
            } else if let data = try? Data(contentsOf: url), let attachment = await store.addPicture(data) {
                append(attachment)
            } else {
                problem = "\(url.lastPathComponent) couldn't be read."
            }
        }
    }
    #endif
}

/// A video from Photos, copied to a temporary file the editor removes once it's kept.
struct TestingPickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Testing Picks", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return TestingPickedMovie(url: copy)
        }
    }
}

/// A note's picture or video preview.
struct TestingThumbnail: View {
    let attachment: TestingAttachment
    let store: TestingNotesStore
    var side: CGFloat = 56

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                .fill(NinaColor.screen)
            if let url = store.thumbnailURL(attachment), let image = TestingThumbnail.image(url) {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: attachment.kind == .video ? "video" : "photo")
                    .foregroundStyle(.secondary)
            }
            if attachment.kind == .video {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.45)) // design-lint: allow play badge on a picture
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(attachment.kind.title)
    }

    static func image(_ url: URL) -> Image? {
        #if os(iOS)
        guard let picture = UIImage(contentsOfFile: url.path(percentEncoded: false)) else { return nil }
        return Image(uiImage: picture)
        #else
        guard let picture = NSImage(contentsOf: url) else { return nil }
        return Image(nsImage: picture)
        #endif
    }
}
