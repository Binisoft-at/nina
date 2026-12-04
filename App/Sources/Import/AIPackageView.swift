import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

/// The AI package (`AppSheet.aiPackage`): three steps on one screen. 1. Photos of labels, foods,
/// recipes and usual meals, and notes – each with a kind and a note; they stay on this device.
/// 2. Download: one zip with the photos, the notes, a README for the AI and what Nina already has,
/// to send to any AI with a short message. 3. Import the answer: the AI's CSV file (chosen,
/// shared to Nina, dropped or pasted) goes into Import & Export's own preview and import with its
/// one Undo; afterwards Nina offers to remove what was sent. Owns its NavigationStack.
struct AIPackageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showsCamera = false
    /// Photos taken since the camera opened (its title counts them).
    @State private var cameraTaken = 0
    @State private var showsFiles = false
    @State private var filePick: AIPackageFilePick = .images
    @State private var messageCopied = false
    @State private var isBuilding = false
    @State private var zipDocument: AIPackageZipDocument?
    @State private var zipName = ""
    /// The items in the zip the Mac's save panel has: sent once it is saved.
    @State private var savingIDs: [UUID] = []
    /// The AI's answer, open in the import preview.
    @State private var answer: AIPackageAnswer?
    /// The answer was imported (set by the preview), so closing it offers to remove what was sent.
    @State private var imported = false
    @State private var askRemove = false
    @State private var problem: String?

    private var store: AIPackageStore { AIPackageStore.current(app) }

    var body: some View {
        NavigationStack {
            form
                .formStyle(.grouped)
                .navigationTitle("AI Package")
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) }
                }
                .dropDestination(for: AIPackageDropped.self) { items, _ in
                    let handled = dropped(items)
                    return handled
                }
        }
        .modifier(AIPackageFilePanels(showsFiles: $showsFiles, pick: filePick, onPicked: filesPicked, document: $zipDocument,
                                      documentName: zipName, onSaved: zipSaved))
        .modifier(AIPackageCameraPresenter(isPresented: $showsCamera, taken: cameraTaken, onPhoto: cameraPhoto))
        .sheet(item: $answer, onDismiss: answerClosed) { answer in
            importSheet(answer)
        }
        .confirmationDialog(removeQuestion, isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive, action: removeSent)
            Button("Keep", role: .cancel) {}
        } message: {
            Text("They're only on this \(AIPackageText.device). Keep them to send them again.")
        }
        .onChange(of: pickerItems) { _, items in picked(items) }
        .onChange(of: app.pendingImport) { _, _ in pickUpPendingImport() }
        .onAppear {
            store.prepare()
            pickUpPendingImport()
        }
        .onDisappear { store.flush() }
        .sheetFrame(minWidth: 600, minHeight: 560)
    }

    private var form: some View {
        Form {
            addSection
            downloadSection
            importSection
            if let problem {
                Section { Text(problem).foregroundStyle(.red) }
            }
        }
    }

    // MARK: 1. Photos and notes

    private var addSection: some View {
        Section {
            addButtons
            if store.items.isEmpty {
                Text(AIPackageText.empty)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.items) { item in
                itemRow(item)
            }
            if store.working > 0 {
                HStack {
                    ProgressView()
                    Text("Adding photos…").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("1 · Add Photos and Notes").info(AIPackageText.addTitle, AIPackageText.addInfo)
        } footer: {
            Text(AIPackageText.addFooter)
        }
    }

    @ViewBuilder
    private var addButtons: some View {
        if BodyPhotoCameraSupport.isAvailable {
            Button("Take Photos", systemImage: "camera", action: openCamera)
        }
        PhotosPicker(selection: $pickerItems, maxSelectionCount: 30, selectionBehavior: .ordered, matching: .images) {
            Label("Choose Photos", systemImage: "photo.on.rectangle.angled")
        }
        #if os(macOS)
        Button("Choose Images…", systemImage: "folder") { pickFiles(.images) }
        #endif
        Button("Add a Note", systemImage: "note.text.badge.plus") { _ = store.addNote() }
    }

    private func itemRow(_ item: AIPackageItem) -> some View {
        let store = self.store
        let id = item.id
        return AIPackageItemRow(item: item, thumbnail: store.thumbnailURL(id),
                                onKind: { kind in store.setKind(kind, for: id) },
                                onNote: { text in store.setNote(text, for: id) },
                                onRemove: { remove([id]) })
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button("Remove", systemImage: "trash", role: .destructive) { remove([id]) }
            }
            .contextMenu {
                Button("Remove", systemImage: "trash", role: .destructive) { remove([id]) }
            }
    }

    // MARK: 2. Download

    private var downloadSection: some View {
        Section {
            downloadButton
            Button(messageCopied ? "Message Copied" : "Copy the Message", systemImage: messageCopied ? "checkmark" : "doc.on.doc") {
                Clipboard.copy(AIPackage.message(appName: AppInfo.name))
                messageCopied = true
            }
        } header: {
            Text("2 · Download AI Package").info(AIPackageText.downloadInfoTitle, AIPackageText.downloadInfo)
        } footer: {
            Text(AIPackageText.downloadFooter)
        }
    }

    @ViewBuilder
    private var downloadButton: some View {
        #if os(macOS)
        HStack(spacing: 10) {
            Button(action: saveZip) {
                downloadLabel
            }
            .primaryActionStyle()
            .disabled(store.items.isEmpty || isBuilding)
            ShareLink(item: shareFile, message: Text(message), preview: SharePreview("\(AppInfo.name) AI Package")) {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
            .disabled(store.items.isEmpty)
            if isBuilding { ProgressView().controlSize(.small) }
        }
        #else
        ShareLink(item: shareFile, message: Text(message), preview: SharePreview("\(AppInfo.name) AI Package")) {
            downloadLabel
        }
        .primaryActionStyle()
        .disabled(store.items.isEmpty)
        #endif
    }

    /// "Download AI Package" with "12 photos · 2.4 MB" under it.
    private var downloadLabel: some View {
        VStack(spacing: 1) {
            Label("Download AI Package", systemImage: "arrow.down.circle")
                .font(.headline)
            if !store.items.isEmpty {
                Text(AIPackage.downloadDetail(photos: store.photoCount, notes: store.noteCount, photoBytes: store.photoBytes))
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AIPackage.downloadTitle(photos: store.photoCount, notes: store.noteCount, photoBytes: store.photoBytes))
    }

    private var shareFile: AIPackageShareFile {
        AIPackageShareFile(app: app, store: store)
    }

    private var message: String {
        AIPackage.message(appName: AppInfo.name)
    }

    // MARK: 3. Import the answer

    private var importSection: some View {
        Section {
            Button("Choose the CSV File…", systemImage: "doc") { pickFiles(.answer) }
            LabeledContent {
                PasteButton(payloadType: String.self) { strings in
                    Task { @MainActor in pasted(strings) }
                }
                .labelStyle(.titleAndIcon)
            } label: {
                Label("Paste the Answer", systemImage: "doc.on.clipboard")
            }
        } header: {
            Text("3 · Import the Answer").info(AIPackageText.importInfoTitle, AIPackageText.importInfo)
        } footer: {
            Text(AIPackageText.importFooter)
        }
    }

    /// Import & Export's preview and import for this answer (one Undo for all of it).
    private func importSheet(_ answer: AIPackageAnswer) -> some View {
        ImportView(initialKind: nil, answer: answer.file, onImported: { imported = true })
            .environment(app)
            .modelContainer(app.container)
            .appearanceFromSettings()
    }

    private var removeQuestion: String {
        let sent = store.sentItems
        let photos = sent.filter(\.hasPhoto).count
        return AIPackage.removeQuestion(photos: photos, notes: sent.count - photos)
    }

    // MARK: Adding

    private func openCamera() {
        problem = nil
        cameraTaken = 0
        showsCamera = true
    }

    private func cameraPhoto(_ data: Data) {
        cameraTaken += 1
        add([data])
    }

    private func picked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        pickerItems = []
        problem = nil
        let store = self.store
        Task {
            var unread = 0
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    unread += 1
                    continue
                }
                let added = await store.addPhoto(data)
                if !added { unread += 1 }
            }
            if unread > 0 { problem = unreadProblem(unread) }
        }
    }

    /// Downscales and adds photos one after the other: images in hand, then files, each read only
    /// when its turn comes (so a big pick never sits in memory at once). `removingFiles`: the files
    /// are Nina's own copies of a drop, removed once read.
    private func add(_ photos: [Data], files: [URL] = [], removingFiles: Bool = false) {
        let store = self.store
        Task {
            var unread = 0
            for data in photos {
                let added = await store.addPhoto(data)
                if !added { unread += 1 }
            }
            for url in files {
                let data = await BodyPhotoImages.read(url)
                if removingFiles { try? FileManager.default.removeItem(at: url) }
                guard let data else {
                    unread += 1
                    continue
                }
                let added = await store.addPhoto(data)
                if !added { unread += 1 }
            }
            if unread > 0 { problem = unreadProblem(unread) }
        }
    }

    private func unreadProblem(_ count: Int) -> String {
        count == 1 ? "1 photo couldn't be read. Try another one." : "\(count) photos couldn't be read. Try others."
    }

    private func pickFiles(_ pick: AIPackageFilePick) {
        problem = nil
        filePick = pick
        showsFiles = true
    }

    private func filesPicked(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            problem = error.localizedDescription
        case .success(let urls):
            switch filePick {
            case .images:
                add([], files: urls)
            case .answer:
                if let url = urls.first { loadAnswer(url, received: false) }
            }
        }
    }

    /// Images dropped: each one a photo. The AI's answer dropped: the import preview.
    private func dropped(_ items: [AIPackageDropped]) -> Bool {
        var photos: [Data] = []
        var files: [URL] = []
        var answers: [ImportDroppedText] = []
        for item in items {
            switch item {
            case .image(let data): photos.append(data)
            case .imageFile(let url): files.append(url)
            case .answer(let text): answers.append(text)
            }
        }
        if let first = answers.first(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            for url in files { try? FileManager.default.removeItem(at: url) }
            showAnswer(ImportLoadedFile(name: first.name, text: first.text))
            return true
        }
        guard !photos.isEmpty || !files.isEmpty else { return false }
        problem = nil
        add(photos, files: files, removingFiles: true)
        return true
    }

    // MARK: Removing

    /// Takes items off the package, with Undo. `afterImport`: the import's toast keeps its Undo –
    /// this one follows once that is gone.
    private func remove(_ ids: Set<UUID>, afterImport: Bool = false) {
        let store = self.store
        let removal = store.remove(ids)
        guard !removal.isEmpty else { return }
        let toasts = app.toasts
        let message = AIPackage.removedText(photos: removal.photos, notes: removal.notes)
        guard afterImport, toasts.current?.undo != nil else {
            toasts.show(message, symbol: "trash") { store.restore(removal) }
            return
        }
        Task { @MainActor in
            var waited = 0
            while toasts.current?.undo != nil, waited < 25 {
                try? await Task.sleep(for: .milliseconds(250))
                waited += 1
            }
            toasts.show(message, symbol: "trash") { store.restore(removal) }
        }
    }

    private func removeSent() {
        remove(Set(store.sentItems.map(\.id)), afterImport: true)
    }

    // MARK: Download

    /// The Mac: the zip is made, then the save panel opens; its items count as sent once it is saved.
    private func saveZip() {
        problem = nil
        isBuilding = true
        let store = self.store
        Task {
            do {
                // The items `write` takes (nothing runs in between on the main actor).
                let ids = store.items.map(\.id)
                let url = try await AIPackageExport.write(app: app, store: store, marksSent: false)
                // Mapped, not read into memory: the temporary file can go right away.
                let data = try await Task.detached(priority: .userInitiated) { try Data(contentsOf: url, options: .alwaysMapped) }.value
                AIPackageExport.discard(url)
                zipName = url.deletingPathExtension().lastPathComponent
                savingIDs = ids
                zipDocument = AIPackageZipDocument(data: data)
            } catch {
                problem = "The AI package couldn't be made: \(error.localizedDescription)"
            }
            isBuilding = false
        }
    }

    private func zipSaved(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            store.markSent(savingIDs, at: Date())
            savingIDs = []
            app.toasts.show("Saved: \(url.lastPathComponent)", symbol: "arrow.down.circle.fill")
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled { problem = "The AI package wasn't saved: \(error.localizedDescription)" }
        }
    }

    // MARK: The answer

    private func pasted(_ strings: [String]) {
        guard let text = strings.first, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        showAnswer(ImportLoadedFile(name: "Pasted answer", text: text))
    }

    /// Reads the answer (coordinated, so a file only in iCloud Drive is downloaded first). A copy
    /// another app sent to Nina is removed once read.
    private func loadAnswer(_ url: URL, received: Bool) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let text = CSV.decode(try ImportBackupFolder.read(url))
            if received { ImportInbox.removeCopy(url) }
            showAnswer(ImportLoadedFile(name: url.lastPathComponent, text: text))
        } catch {
            problem = "Couldn't read \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    private func showAnswer(_ file: ImportLoadedFile) {
        problem = nil
        imported = false
        answer = AIPackageAnswer(file: file)
    }

    /// A CSV shared to Nina (from the AI's app) while this screen is open comes here.
    private func pickUpPendingImport() {
        guard case .aiPackage? = app.sheet, let url = app.pendingImport else { return }
        app.pendingImport = nil
        loadAnswer(url, received: true)
    }

    /// After an import of the answer: remove what was sent?
    private func answerClosed() {
        guard imported else { return }
        imported = false
        if !store.sentItems.isEmpty { askRemove = true }
    }

    private func close() {
        store.flush()
        dismiss()
    }
}
