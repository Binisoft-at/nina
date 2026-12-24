import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

/// The AI package (`AppSheet.aiPackage`), round 6: a "Step 1 of 3" header and the three steps as a
/// timeline. 1. What the AI should do (round 8: the words, quick picks and the days – the package
/// then carries those days and the README asks for diary rows that only add), and photos of
/// labels, foods, recipes and usual meals, and notes – a grid of tiles with their kind; a tap
/// changes the kind and the note; they stay on this device. 2. Download: one zip
/// with the photos, the notes, a README for the AI and what Nina already has, to send to any AI
/// with a short message – the sheet's primary button (iPhone: the bottom bar; Mac: the footer).
/// 3. Import the answer: the AI's CSV file (chosen, shared to Nina, dropped or pasted) goes into
/// Import & Export's own preview and import with its one Undo; afterwards Nina offers to remove
/// what was sent.
struct AIPackageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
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
    /// The zip in the Mac's save panel has the request: sent once it is saved.
    @State private var savingRequest = false
    /// The AI's answer, open in the import preview.
    @State private var answer: AIPackageAnswer?
    /// The answer was imported (set by the preview), so closing it offers to remove what was sent.
    @State private var imported = false
    @State private var askRemove = false
    @State private var problem: String?
    /// The photo or note open in the edit sheet.
    @State private var editing: AIPackageEdit?

    private var store: AIPackageStore { AIPackageStore.current(app) }

    var body: some View {
        container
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
    }

    /// iPhone and iPad: Close in the navigation bar, Download in the bottom bar. The Mac: the
    /// sheet's footer – Close (Esc) and Download AI Package (Return).
    @ViewBuilder
    private var container: some View {
        #if os(macOS)
        SheetScaffold(title: "AI Package", closeTitle: "Close", primary: downloadAction, onClose: close, minWidth: 600, minHeight: 560) {
            page
        }
        #else
        NavigationStack {
            page
                .navigationTitle("AI Package")
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) }
                }
                .safeAreaBar(edge: .bottom) { downloadBar }
        }
        .sheetFrame(minWidth: 600, minHeight: 560)
        #endif
    }

    private var page: some View {
        let today = app.today
        let current = AIPackage.currentStep(items: store.items, request: store.request, today: today)
        let note = AIPackage.stepNote(items: store.items, request: store.request, today: today)
        return ScrollView {
            VStack(alignment: .leading, spacing: NinaSpace.xl) {
                StepHeader(index: current, count: 3, title: AIPackageText.stepTitle(current), note: note)
                VStack(alignment: .leading, spacing: 0) {
                    AIPackageStep(number: 1, title: AIPackageText.stepTitle(0), state: .of(0, current: current),
                                  info: NinaInfo(AIPackageText.addTitle, AIPackageText.addInfo)) {
                        VStack(alignment: .leading, spacing: NinaSpace.l) {
                            AIPackageRequestBlock(store: store, today: today, onClear: clearRequest)
                            Divider()
                            addStep
                        }
                    }
                    AIPackageStep(number: 2, title: "Download the Package", state: .of(1, current: current),
                                  info: NinaInfo(AIPackageText.downloadInfoTitle, AIPackageText.downloadInfo)) {
                        downloadStep
                    }
                    AIPackageStep(number: 3, title: "Import the Answer", state: .of(2, current: current),
                                  info: NinaInfo(AIPackageText.importInfoTitle, AIPackageText.importInfo), isLast: true) {
                        importStep
                    }
                }
                if let problem {
                    Label(problem, systemImage: NinaTone.alert.symbol)
                        .foregroundStyle(NinaColor.alertInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(NinaSpace.l)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(NinaColor.screen)
        .dropDestination(for: AIPackageDropped.self) { items, _ in
            let handled = dropped(items)
            return handled
        }
        .sheet(item: $editing) { (edit: AIPackageEdit) in
            editSheet(edit.id)
        }
    }

    // MARK: 1. Photos and notes

    private var addStep: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            Text(store.request.isActive ? "Photos and notes (if you like)" : "Photos and notes")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
            NinaFlow {
                addButtons
            }
            if store.items.isEmpty {
                Text(AIPackageText.empty)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                grid
            }
            if store.working > 0 {
                HStack(spacing: NinaSpace.s) {
                    ProgressView()
                    Text("Adding photos…").foregroundStyle(.secondary)
                }
            }
            Text(AIPackageText.addFooter)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var addButtons: some View {
        if BodyPhotoCameraSupport.isAvailable {
            Button("Take Photos", systemImage: "camera", action: openCamera)
                .ninaCardAction()
        }
        // `.current`: the photo as it is in the library (no conversion on the way), at full quality.
        PhotosPicker(selection: $pickerItems, maxSelectionCount: 30, selectionBehavior: .ordered, matching: .images,
                     preferredItemEncoding: .current) {
            Label(Self.photosTitle, systemImage: "photo.on.rectangle.angled")
        }
        .ninaCardAction()
        #if os(macOS)
        Button("From Files…", systemImage: "folder") { pickFiles(.images) }
            .ninaCardAction()
        #endif
        Button("Add a Note", systemImage: "note.text.badge.plus") { editing = AIPackageEdit(id: store.addNote()) }
            .ninaCardAction()
    }

    /// The Mac has two pickers side by side, so each says where it picks from (Photos, Files…).
    #if os(macOS)
    private static let photosTitle = "From Photos"
    #else
    private static let photosTitle = "Choose Photos"
    #endif

    /// Three square tiles a row (four on the Mac); touch and hold (right-click) for Edit and Remove.
    private var grid: some View {
        let store = self.store
        return LazyVGrid(columns: gridColumns, alignment: .leading, spacing: NinaSpace.m) {
            ForEach(store.items) { (item: AIPackageItem) in
                AIPackageTile(item: item, thumbnail: store.thumbnailURL(item.id)) {
                    editing = AIPackageEdit(id: item.id)
                }
                .contextMenu {
                    Button("Edit…", systemImage: "pencil") { editing = AIPackageEdit(id: item.id) }
                    Button("Remove", systemImage: "trash", role: .destructive) { remove([item.id]) }
                }
            }
        }
    }

    private var gridColumns: [GridItem] {
        #if os(macOS)
        let count = 4
        #else
        let count = 3
        #endif
        return Array(repeating: GridItem(.flexible(), spacing: NinaSpace.s, alignment: .top), count: count)
    }

    private func editSheet(_ id: UUID) -> some View {
        AIPackageItemSheet(store: store, id: id) { remove([id]) }
            .environment(app)
            .appearanceFromSettings()
    }

    // MARK: 2. Download

    private var downloadStep: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            Text(downloadSummary)
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
            Text(AIPackageText.downloadFooter)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NinaFlow {
                Button(messageCopied ? "Message Copied" : "Copy the Message", systemImage: messageCopied ? "checkmark" : "doc.on.doc") {
                    ImportClipboard.copy(message)
                    messageCopied = true
                }
                .ninaCardAction()
                #if os(macOS)
                ShareLink(item: shareFile, message: Text(message), preview: SharePreview("\(AppInfo.name) AI Package")) {
                    Label("Share…", systemImage: "square.and.arrow.up")
                }
                .ninaCardAction()
                .disabled(!hasContent)
                #endif
            }
        }
        .onChange(of: message) { _, _ in messageCopied = false }
    }

    /// Something to send: a request or a photo or note.
    private var hasContent: Bool {
        !store.items.isEmpty || store.request.isActive
    }

    /// The days of the request in the package (0 without one).
    private var requestDays: Int {
        store.request.isActive ? store.request.range(today: app.today).days : 0
    }

    /// "Your request for Thu, Jan 10 – Sat, Jan 12 (3 days), 2 photos, about 2.4 MB – with a README for
    /// the AI." / what to do first.
    private var downloadSummary: String {
        guard hasContent else { return "Ask for something or add a photo or a note first – then the package is one tap away." }
        let size = AIPackage.sizeText(bytes: AIPackage.estimatedBytes(photoBytes: store.photoBytes))
        var parts: [String] = []
        if store.request.isActive {
            let range = store.request.range(today: app.today)
            parts.append("Your request for \(AIPackageDates.range(range, today: app.today)) (\(AIPackageRequest.daysText(range.days)))")
        }
        if !store.items.isEmpty { parts.append(AIPackage.countText(photos: store.photoCount, notes: store.noteCount)) }
        return parts.joined(separator: ", ") + ", about \(size) – with a README for the AI."
    }

    /// The Mac's footer button: the zip is made, then the save panel opens.
    private var downloadAction: SheetAction {
        SheetAction(AIPackage.downloadTitle(days: requestDays, photos: store.photoCount, notes: store.noteCount, photoBytes: store.photoBytes),
                    symbol: "arrow.down.circle", isDisabled: !hasContent, isWorking: isBuilding) {
            saveZip()
        }
    }

    /// iPhone and iPad: Download AI Package shares the zip (built when a target is picked), with
    /// "12 photos · 2.4 MB" under it.
    private var downloadBar: some View {
        ShareLink(item: shareFile, message: Text(message), preview: SharePreview("\(AppInfo.name) AI Package")) {
            downloadLabel
        }
        .ninaPrimaryAction()
        .disabled(!hasContent)
        .padding(.horizontal, NinaSpace.l)
        .padding(.top, NinaSpace.s)
        .padding(.bottom, NinaSpace.xs)
    }

    /// "Download AI Package" with "12 photos · 2.4 MB" under it; at the accessibility sizes just
    /// "Download" (the sheet is the AI Package), one line centred over the detail.
    private var downloadLabel: some View {
        VStack(spacing: 1) {
            Label(typeSize.isAccessibilitySize ? "Download" : "Download AI Package", systemImage: "arrow.down.circle")
                .font(.headline)
            if hasContent {
                Text(AIPackage.downloadDetail(days: requestDays, photos: store.photoCount, notes: store.noteCount,
                                              photoBytes: store.photoBytes))
                    .font(NinaFont.note)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AIPackage.downloadTitle(days: requestDays, photos: store.photoCount, notes: store.noteCount,
                                                    photoBytes: store.photoBytes))
    }

    private var shareFile: AIPackageShareFile {
        AIPackageShareFile(app: app, store: store)
    }

    /// What to paste with the zip; with a request its words and days.
    private var message: String {
        AIPackage.message(appName: AppInfo.name, request: store.request, today: app.today)
    }

    // MARK: 3. Import the answer

    private var importStep: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            Label(dropText, systemImage: "arrow.down.doc")
                .font(NinaFont.row)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 64)
                .padding(NinaSpace.m)
                .background {
                    RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                }
            NinaFlow {
                Button { pickFiles(.answer) } label: {
                    NinaButtonLabel("Choose the CSV File…", symbol: "doc")
                }
                .ninaCardAction()
                ImportPasteButton { strings in pasted(strings) }
            }
            Text(AIPackageText.importFooter)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The drop zone's words: iPhone takes the file from the AI's app or Files; iPad and Mac also a drop.
    private var dropText: String {
        PlatformInfo.isPhone ? "The AI answers with one file: nina-import.csv" : "Drop the AI's answer here (nina-import.csv)"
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

    /// Adds photos one after the other (full quality, `AIPackagePhotos`): images in hand, then files, each read only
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

    // MARK: The request

    /// Clears the words and days, with Undo.
    private func clearRequest() {
        let store = self.store
        let before = store.request
        guard before != AIPackageRequest() else { return }
        store.clearRequest()
        app.toasts.show("Request cleared", symbol: "xmark.circle") { store.restoreRequest(before) }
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
                let asked = store.request.isActive
                let url = try await AIPackageExport.write(app: app, store: store, marksSent: false)
                // Mapped, not read into memory: the temporary file can go right away.
                let data = try await Task.detached(priority: .userInitiated) { try Data(contentsOf: url, options: .alwaysMapped) }.value
                AIPackageExport.discard(url)
                zipName = url.deletingPathExtension().lastPathComponent
                savingIDs = ids
                savingRequest = asked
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
            if savingRequest { store.markRequestSent(today: app.today) }
            savingIDs = []
            savingRequest = false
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

    /// Reads the answer off the main thread (coordinated, so a file only in iCloud Drive is
    /// downloaded first). A copy another app sent to Nina is removed once read.
    private func loadAnswer(_ url: URL, received: Bool) {
        problem = nil
        Task {
            do {
                showAnswer(try await ImportFileReader.read(url, received: received))
            } catch {
                AppLog.warning("AI package answer not read: \(LogText.error(error))", category: "import")
                problem = "Couldn't read \(url.lastPathComponent): \(error.localizedDescription)"
            }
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
