import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#endif

/// Import & Export, a hub of cards (round 6): the AI Package; one setup prompt for another AI that
/// writes goals & settings, foods, meals & recipes and the weight & body history at once; a drop
/// zone for the AI's answer or a file (paste, a file picker or a drop – the format is found from
/// each block's first line) with a preview before anything changes; a backup of everything with a
/// restore and the weekly backup; then each format on its own (goals & settings, foods, meals &
/// recipes, diary, weight & body) with its prompt and an export.
/// Importing the same file again updates instead of duplicating, and only what the file changed.
/// With `answer` (the AI package's answer, AIPackageView) it shows only that file's preview and
/// Import – the same reading, preview, import and one Undo – then calls `onImported`.
/// `ImportView(quick:)` is Import CSV: only the paste area, the preview and Import, the clipboard
/// switch and a way to all options; with a file (found on the clipboard) its preview at once.
struct ImportView: View {
    let initialKind: ImportKind?
    let answer: ImportLoadedFile?
    let onImported: (() -> Void)?
    let style: ImportViewStyle

    init(initialKind: ImportKind?, answer: ImportLoadedFile? = nil, onImported: (() -> Void)? = nil) {
        self.initialKind = initialKind
        self.answer = answer
        self.onImported = onImported
        style = answer == nil ? .hub : .answer
    }

    /// Import CSV; `file`: text from the clipboard to preview right away.
    init(quick file: ImportLoadedFile?) {
        initialKind = nil
        answer = file
        onImported = nil
        style = .quick
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var kind: ImportKind = .foods
    @State private var text = ""
    /// A file read in (or dropped): shown by name instead of in the text field.
    @State private var loadedFile: ImportLoadedFile?
    @State private var previews: [ImportPreview] = []
    /// Blocks of the AI's answer that weren't recognised.
    @State private var unrecognised: [String] = []
    @State private var isReading = false
    @State private var setupCopied = false
    @State private var promptCopied = false
    /// The prompts, made when the format or the data changes (not on every keystroke).
    @State private var setupPrompt = ""
    @State private var formatPrompt = ""
    @State private var picker: ImportPicker = .csv
    @State private var showFilePicker = false
    @State private var exportFile: CSVFile?
    @State private var exportName = ""
    @State private var problem: String?
    /// What went wrong with a backup or a restore (shown in the backup section).
    @State private var backupProblem: String?
    /// Body values of a settings preview the person unticked (`SettingsChange.key`).
    @State private var untickedBody: Set<String> = []
    /// Diary rows from the last 14 days also go to Apple Health (off: they likely are there already).
    @State private var writeToHealth = false
    /// "Turn on coach reminders?" after an import that set up the plan.
    @State private var askReminders = false
    // Back up & restore.
    @State private var backupFolder: URL?
    @State private var isBackingUp = false
    @State private var restore: ImportRestore?
    @State private var useBackupProfile = false
    /// A restore that is running (its records are added off the main thread, in batches).
    @State private var restoring = ImportRestoreProgress()
    /// What went wrong choosing the automatic backup's folder.
    @State private var autoBackupProblem: String?
    @AppStorage(ImportBackupFiles.photosKey) private var includePhotos = true
    @AppStorage(ImportBackupFiles.lastKey) private var lastBackup: Double = 0
    /// The AI package's answer has been read in.
    @State private var tookAnswer = false
    /// Look for one of Nina's files on the clipboard when Nina comes to the front (this device).
    @AppStorage(ImportClipboard.checkKey) private var checkClipboard = true

    var body: some View {
        container {
            form
                .formStyle(.grouped)
                .interactiveDismissDisabled(restoring.isRunning)
                .fileImporter(isPresented: $showFilePicker, allowedContentTypes: picker.types) { result in
                    picked(result)
                }
                .fileExporter(isPresented: isExporting, document: exportFile, contentType: .commaSeparatedText,
                              defaultFilename: exportName) { result in
                    if case .failure(let error) = result { problem = error.localizedDescription }
                }
                .fileMover(isPresented: isMovingBackup, file: backupFolder) { result in
                    backupMoved(result)
                }
                .dropDestination(for: ImportDroppedText.self) { items, _ in
                    let handled = dropped(items)
                    return handled
                }
                .onChange(of: kind) { _, _ in
                    promptCopied = false
                }
                .onChange(of: app.pendingImport) { _, _ in
                    // Only while this sheet stays open. When the app closes it to open Import &
                    // Export again for the file (or this one sits in My Plan), the new sheet picks
                    // the file up – taking it here would lose it with this sheet.
                    if app.sheetTakesImports, style != .answer { pickUpPendingImport() }
                }
                .onChange(of: app.pendingPaste) { _, _ in
                    // One of Nina's files found on the clipboard while this sheet is open.
                    if app.sheetTakesImports, style != .answer { pickUpPendingPaste() }
                }
                .task(id: ImportPromptKey(kind: kind, version: app.dataVersion)) {
                    // Only the hub shows the prompts.
                    if style == .hub { makePrompts() }
                }
                .coachRemindersPrompt(isPresented: $askReminders) { dismiss() }
                .onAppear {
                    if let initialKind { kind = initialKind }
                    if let answer {
                        takeAnswer(answer)
                    } else {
                        pickUpPendingImport()
                        pickUpPendingPaste()
                        // File → Back Up Nina… (⇧⌘B): straight to Back Up Everything.
                        if style == .hub, ImportBackupRequest.take(), !isBackingUp { makeBackup() }
                    }
                }
        }
    }

    private var title: String {
        switch style {
        case .hub: "Import & Export"
        case .answer: "Import the Answer"
        case .quick: "Import CSV"
        }
    }

    /// iPhone and iPad: a navigation bar with Close, and Import in the bottom bar once there is a
    /// preview. The Mac: the sheet's footer with Close (Esc); Import stays under the preview, so
    /// Return in the paste field never imports.
    @ViewBuilder
    private func container<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        #if os(macOS)
        SheetScaffold(title: title, closeTitle: "Close", onClose: close, minWidth: 600, minHeight: 540) {
            content()
        }
        #else
        NavigationStack {
            content()
                .navigationTitle(title)
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", action: close)
                            .disabled(restoring.isRunning)
                    }
                }
                .safeAreaBar(edge: .bottom) { importBar }
        }
        .sheetFrame(minWidth: 600, minHeight: 540)
        #endif
    }

    /// Not while a restore is adding records.
    private func close() {
        guard !restoring.isRunning else { return }
        dismiss()
    }

    /// The hub (round 6): four cards – the AI Package, the setup prompt, a file or an answer to
    /// bring in (its preview follows), back up & restore – then the formats with their prompts and
    /// exports. Opened for one format (Foods → Import Foods…, Body → Import History…) the formats
    /// come first, with that format picked.
    private var form: some View {
        Form {
            switch style {
            case .answer: answerSections
            case .quick: quickSections
            case .hub: hub
            }
        }
        .ninaListSurface()
    }

    @ViewBuilder
    private var hub: some View {
        if formatsFirst { formatsSection }
        aiPackageSection
        setupSection
        bringInSection
        previewSections
        problemSection
        backupSections
        if !formatsFirst { formatsSection }
    }

    @ViewBuilder
    private var problemSection: some View {
        if let problem {
            Section {
                Label(problem, systemImage: NinaTone.alert.symbol)
                    .foregroundStyle(NinaColor.alertInk)
            }
            .ninaRowSurface()
        }
    }

    /// Opened for one format: its prompt and export matter more than the rest of the hub.
    private var formatsFirst: Bool { initialKind != nil }

    // MARK: Sections

    /// 1. The AI Package, recommended: a forest strip, one line and Open AI Package.
    private var aiPackageSection: some View {
        Section {
            #if os(macOS)
            // The Mac's grouped form keeps its row insets: a rounded strip of its own instead of
            // a square one inset in the row, and no separator under it.
            ImportAIPackageStrip()
                .clipShape(RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous))
                .listRowSeparator(.hidden)
            #else
            // The strip brings its own row background: a surface on each row, none on the Section.
            // No separator under it: the strip's colour edge is the line (the list's own line
            // started under the title and showed as a pale stripe on the green in dark mode).
            ImportAIPackageStrip()
                .listRowInsets(EdgeInsets())
                .ninaRowSurface { NinaColor.forestGradient }
                .listRowSeparator(.hidden)
            #endif
            Text("Ask for a plan or add photos of labels and meals → your AI → import its answer.")
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
                .info(ImportInfo.aiPackageTitle, ImportInfo.aiPackage)
                .ninaRowSurface()
            Button(action: openAIPackage) {
                NinaButtonLabel("Open AI Package", symbol: "shippingbox")
            }
            .ninaCardAction()
            .ninaRowSurface()
        }
    }

    /// In the main window (on the Mac also from the Settings window, which stays as it is).
    private func openAIPackage() {
        #if os(macOS)
        MainWindow.bringForward()
        #endif
        app.present(.aiPackage)
    }

    /// Import CSV: paste (or choose a file), its preview and Import; then the clipboard switch and
    /// the way to everything else.
    @ViewBuilder
    private var quickSections: some View {
        Section {
            pasteArea
            importButtons
        } footer: {
            Text(importFooter)
        }
        .ninaRowSurface()
        previewSections
        problemSection
        Section {
            clipboardToggle
            Button(action: openAllOptions) {
                NinaButtonLabel("All Import & Export Options", symbol: "square.and.arrow.down.on.square")
            }
            .ninaCardAction()
        } footer: {
            Text("Prompts for your AI, the formats, exports, backups and the AI Package.")
        }
        .ninaRowSurface()
    }

    /// "Check the Clipboard When Nina Opens", with what it does in the ⓘ. The app's tint, as every
    /// other switch.
    private var clipboardToggle: some View {
        Toggle(isOn: $checkClipboard) {
            Text("Check the Clipboard When Nina Opens")
                .info(ImportInfo.clipboardTitle, ImportInfo.clipboard)
        }
    }

    private func openAllOptions() {
        #if os(macOS)
        MainWindow.bringForward()
        #endif
        app.present(.importData(nil))
    }

    /// The AI package's answer: the file, its preview and Import.
    @ViewBuilder
    private var answerSections: some View {
        Section {
            if let loadedFile {
                ImportLoadedFileLabel(file: loadedFile)
            }
        } footer: {
            Text("Nothing changes until you import, and entries you logged are never changed. One Undo takes it all back.")
        }
        .ninaRowSurface()
        previewSections
        problemSection
    }

    @ViewBuilder
    private var backupSections: some View {
        ImportBackupSection(includePhotos: $includePhotos, lastBackup: newestBackup, isWorking: isBackingUp, problem: backupProblem,
                            onBackUp: { makeBackup() }, onRestore: { chooseBackup() })
        if let restore {
            ImportRestoreSection(restore: restore, useBackupProfile: $useBackupProfile, readiness: restoreReadiness,
                                 progress: restoring, onRestore: { restoreBackup() }, onCancel: { self.restore = nil })
        }
        ImportAutoBackupSection(onChooseFolder: { chooseAutoBackupFolder() }, onRestore: { readBackup($0) }, problem: autoBackupProblem)
    }

    /// Whether a restore now can't add what iCloud is still bringing to this device.
    private var restoreReadiness: BackupRestoreReadiness {
        BackupRestoreReadiness(app.sync.state)
    }

    /// This device's newest backup, saved by hand or automatically (seconds since 1970).
    private var newestBackup: Double {
        max(lastBackup, ImportAutoBackup.shared.state.lastSuccess?.timeIntervalSince1970 ?? 0)
    }

    /// 2. One sentence, Copy Prompt and a share button; what to tell the AI is in the ⓘ.
    private var setupSection: some View {
        Section {
            Text("One prompt sets up your goal, targets, meal times, foods and meals in any AI.")
                .font(NinaFont.row)
                .fixedSize(horizontal: false, vertical: true)
            ImportPromptButtons(copied: setupCopied, shareItem: setupPrompt, shareLabel: "Share the Setup Prompt") {
                ImportClipboard.copy(setupPrompt.isEmpty ? ImportPrompts.setup(app: app) : setupPrompt)
                setupCopied = true
            }
        } header: {
            Text("Set Up Nina with Your AI").info(ImportInfo.setupTitle, ImportInfo.setup)
        }
        .ninaRowSurface()
    }

    /// 3. The drop zone: paste the AI's answer, choose its file or drop one; the format is found
    /// from each block's first line.
    private var bringInSection: some View {
        Section {
            pasteArea
            importButtons
            clipboardToggle
        } header: {
            Text("Bring In a File or an Answer").info(ImportInfo.importTitle, ImportInfo.importText)
        } footer: {
            Text(importFooter)
        }
        .ninaRowSurface()
    }

    /// 5. Formats & prompts: the format chips, what the format holds, its prompt and its export.
    private var formatsSection: some View {
        Section {
            ImportFormatChips(kind: $kind)
            Text(kind.subtitle)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .info(kind.title, ImportInfo.format(kind))
            ImportPromptButtons(copied: promptCopied, shareItem: formatPrompt, shareLabel: "Share the \(kind.shortTitle) Prompt") {
                ImportClipboard.copy(formatPrompt.isEmpty ? ImportPrompts.format(kind, app: app) : formatPrompt)
                promptCopied = true
            }
            ImportExportMenu(kind: kind, onSave: { export(kind) }, onCopy: { copyExport(kind) })
        } header: {
            Text("Formats & Prompts").info(ImportInfo.exportTitle, ImportInfo.export)
        } footer: {
            // Only the foods file has a barcode column (Excel would turn the codes into numbers).
            Text("Each format has its own prompt and a CSV export in the same columns: edit it in Numbers (in Excel: Data → From Text/CSV\(kind == .foods ? ", with the barcode column as Text" : "")) and import it again – rows keep their id, so only what you changed changes.")
        }
        .ninaRowSurface()
    }

    @ViewBuilder
    private var pasteArea: some View {
        if let loadedFile {
            HStack {
                ImportLoadedFileLabel(file: loadedFile)
                Spacer()
                Button("Clear", systemImage: "xmark.circle.fill") { clear() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
            // The row's line starts at the card's edge, like every other line on the sheet (it
            // followed the file name, past the document icon, and looked indented).
            .alignmentGuide(.listRowSeparatorLeading) { (_: ViewDimensions) -> CGFloat in 0 }
        } else {
            TextField(pastePrompt, text: $text, axis: .vertical)
                .lineLimit(3...12)
                .font(NinaFont.row)
                .padding(NinaSpace.m)
                .background {
                    RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                }
                .accessibilityLabel("The AI's answer")
        }
    }

    /// iPhone: paste; iPad and Mac: paste or drop.
    private var pastePrompt: String {
        PlatformInfo.isPhone ? "Paste the AI's answer here" : "Paste the AI's answer here, or drop a file"
    }

    /// Side by side; at the accessibility text sizes, or where they don't fit on one line, stacked,
    /// so "Choose File…" never breaks mid-word. The text size decides first; below it ViewThatFits
    /// measures the row with one-line titles (`lineLimit(1)`). No `fixedSize()` on the buttons: in
    /// the List row it turned "Choose File…" into a tall, narrow capsule with only its icon. Side by
    /// side the pair is one height: the row takes its tallest button's height (only vertically) and
    /// the labels fill it (`importPairHeight`) – the clipboard symbol is taller than the document.
    @ViewBuilder
    private var importButtons: some View {
        if typeSize.isAccessibilitySize {
            stackedImportButtons
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.m) {
                    pasteButton
                    chooseFileButton
                    Spacer(minLength: 0)
                    previewButton
                }
                .lineLimit(1)
                .fixedSize(horizontal: false, vertical: true)
                stackedImportButtons
            }
        }
    }

    private var stackedImportButtons: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            pasteButton
            chooseFileButton
            previewButton
        }
    }

    private var pasteButton: some View {
        ImportPasteButton { strings in pasted(strings) }
    }

    /// Its label is a plain icon-and-title stack, like the dimmed Paste beside it (a `Label` in a
    /// list row takes a wider gap).
    private var chooseFileButton: some View {
        Button {
            picker = .csv
            showFilePicker = true
        } label: {
            NinaButtonLabel("Choose File…", symbol: "doc")
                .importPairHeight()
        }
        .ninaCardAction()
    }

    @ViewBuilder
    private var previewButton: some View {
        if loadedFile == nil, hasText {
            Button("Preview", systemImage: "eye") { makePreview(text) }
                .ninaLink()
        }
    }

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// For any of Nina's files – the AI's answer or one exported and edited (the quick
    /// Import CSV sheet takes either). On iPhone it stays two lines at the default text size, so
    /// the last card of the quick sheet stays clear of the Import bar.
    private var importFooter: String {
        #if os(macOS)
        return "Click Paste, choose a CSV file or drop one on this window – an AI's answer or one you edited. You see a preview first; it's all read on this Mac."
        #else
        return "Paste or choose a CSV – an AI's answer or one you edited. It's read on this device, with a preview first."
        #endif
    }

    @ViewBuilder
    private var previewSections: some View {
        if isReading {
            Section {
                HStack {
                    ProgressView()
                    Text("Reading…").foregroundStyle(.secondary)
                }
            }
            .ninaRowSurface()
        }
        if !unrecognised.isEmpty {
            Section {
                ForEach(unrecognised, id: \.self) { note in
                    Text(note).font(NinaFont.note).foregroundStyle(NinaColor.outsideInk)
                }
            } header: {
                Text("Not Recognised").info(ImportInfo.unrecognisedTitle, ImportInfo.unrecognised)
            }
            .ninaRowSurface()
        }
        let headline = answerHeadline
        if let headline {
            ImportAnswerHeadline(parts: headline, addOnly: addOnly)
        }
        ForEach(Array(previews.enumerated()), id: \.offset) { offset, preview in
            // iPhone and iPad: the note about Import under the last preview's last section (an
            // empty section of its own put a whole section gap above it).
            let note = offset == previews.count - 1 ? importNote : nil
            if let settings = preview.settings {
                ImportSettingsPreview(summary: preview.summary, result: settings.result, notes: preview.skipped,
                                      unticked: $untickedBody, importNote: note)
            } else {
                // Under the answer's headline the diary's own summary would say the same again.
                ImportRowsPreview(preview: preview, offerHealth: offerHealth(preview), addOnly: addOnly,
                                  showsSummary: headline == nil || preview.kind != .diary, writeToHealth: $writeToHealth,
                                  importNote: note)
            }
        }
        #if os(macOS)
        if !previews.isEmpty {
            importSection
        }
        #endif
    }

    /// The note under the last preview on iPhone and iPad ("Nothing changes until you tap Import.
    /// …", with the ⓘ about Undo); the Mac has it under its Import button (`importSection`).
    private var importNote: String? {
        #if os(macOS)
        return nil
        #else
        return importButtonFooter
        #endif
    }

    /// The AI Package's answer – a file named like it, or opened from the AI Package: its diary rows
    /// only add, nothing logged changes (`DiaryImportMerge.Mode.addOnly`).
    private var addOnly: Bool {
        style == .answer || AIPackage.isAnswerFile(loadedFile?.name)
    }

    /// Over the previews of an answer with diary rows: "Adds 9 entries on 3 days", then "2 already
    /// there · 1 new food" – also for a diary file alone in add-only mode.
    private var answerHeadline: [String]? {
        guard let diary = previews.first(where: { $0.kind == .diary })?.diaryResult else { return nil }
        guard previews.count > 1 || addOnly else { return nil }
        let foods = previews.first { $0.kind == .foods }
        let recipes = previews.first { $0.kind == .recipes }
        return DiaryImportMerge.headlineParts(diary: diary, newFoods: foods?.creates ?? 0, updatedFoods: foods?.updates ?? 0,
                                              newRecipes: recipes?.creates ?? 0, updatedRecipes: recipes?.updates ?? 0)
    }

    /// Under the preview on the Mac: Import (All) with the ⓘ about Undo beside it. iPhone and iPad
    /// have Import in the bottom bar, and the note with its ⓘ under the last preview (`importNote`).
    @ViewBuilder
    private var importSection: some View {
        Section {
            importButtonRow
        } footer: {
            Text(importButtonFooter)
        }
    }

    /// Import (All), with the ⓘ about Undo right beside it (not inside the button).
    private var importButtonRow: some View {
        HStack {
            Button(importTitle) { apply() }
                .buttonStyle(.borderedProminent)
                .tint(NinaColor.actionFill)
                .disabled(!canImport)
            InfoButton(ImportInfo.undoTitle, ImportInfo.undo)
        }
    }

    /// iPhone and iPad: Import in the sheet's bottom bar while there is a preview.
    @ViewBuilder
    private var importBar: some View {
        if !previews.isEmpty {
            SheetActionBar(primary: SheetAction(importTitle, symbol: "square.and.arrow.down", isDisabled: !canImport) { apply() })
        }
    }

    private var importTitle: String { previews.count > 1 ? "Import All" : "Import" }

    private var canImport: Bool {
        previews.contains { $0.hasChanges(excluding: untickedBody) }
    }

    private var importButtonFooter: String {
        #if os(macOS)
        let until = "Nothing changes until you click Import."
        #else
        let until = "Nothing changes until you tap Import."
        #endif
        if addOnly { return until + " Entries you logged stay as they are, and what is already there isn't added twice." }
        return until + " Importing again updates instead of duplicating, and only what the file changed."
    }

    /// Diary rows from the last 14 days while Nina writes meals to Apple Health on this device.
    /// Where the switch isn't offered (the Mac, Health writing off, only older rows), imported rows
    /// never go to Apple Health – no other device writes them later either (docs/HEALTH.md).
    private func offerHealth(_ preview: ImportPreview) -> Bool {
        preview.kind == .diary && preview.recentRows > 0 && app.health.isAvailable && app.health.options.contains(.writeDiary)
    }

    // MARK: Prompts

    private func makePrompts() {
        setupPrompt = ImportPrompts.setup(app: app)
        formatPrompt = ImportPrompts.format(kind, app: app)
    }

    // MARK: Reading

    private func makePreview(_ text: String) {
        problem = nil
        untickedBody = []
        unrecognised = []
        writeToHealth = false
        isReading = true
        let selected = kind
        let mode: DiaryImportMerge.Mode = addOnly ? .addOnly : .update
        Task {
            let split = await Task.detached(priority: .userInitiated) { ImportBundle.split(text) }.value
            var parts = split.parts.map { (kind: $0.kind, text: $0.text) }
            if parts.isEmpty {
                parts = [(kind: selected, text: ImportBundle.fallbackText(text))]
            } else if parts.count == 1, let only = parts.first {
                kind = only.kind
            }
            // Settings first, then foods, so meals, recipes and the diary find the foods of the
            // same answer. Right after launch the library's first build may still be running: wait for it.
            await app.library.ready()
            var built: [ImportPreview] = []
            var foods = Set<String>()
            for part in parts.sorted(by: { order($0.kind) < order($1.kind) }) {
                let preview = await ImportPreview.make(kind: part.kind, text: part.text, app: app, bundleFoods: foods, mode: mode)
                foods.formUnion(preview.foodNames)
                built.append(preview)
            }
            previews = built
            unrecognised = split.parts.isEmpty ? [] : split.unrecognised
            isReading = false
            if built.allSatisfy({ $0.lines.isEmpty && $0.skipped.isEmpty && $0.wishes.isEmpty }) {
                problem = "Nothing found to import. The first line of each part must be the header the prompt describes."
            }
        }
    }

    private func pasted(_ strings: [String]) {
        guard let pasted = strings.first, !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        loadedFile = nil
        text = pasted
        makePreview(pasted)
    }

    private func dropped(_ items: [ImportDroppedText]) -> Bool {
        guard let item = items.first, !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        use(ImportLoadedFile(name: item.name, text: item.text))
        return true
    }

    /// The AI package's answer, once.
    private func takeAnswer(_ file: ImportLoadedFile) {
        guard !tookAnswer else { return }
        tookAnswer = true
        use(file)
    }

    private func use(_ file: ImportLoadedFile) {
        loadedFile = file
        text = ""
        // Kind and size only: a file's name can name the person (the log is copied for support).
        AppLog.info("Import file read: \(LogText.file(name: file.name, bytes: file.text.utf8.count))", category: "import")
        makePreview(file.text)
    }

    private func clear() {
        loadedFile = nil
        text = ""
        previews = []
        unrecognised = []
        problem = nil
    }

    private func picked(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            switch picker {
            case .csv: load(url)
            case .backup: readBackup(url)
            case .backupFolder: autoBackupProblem = ImportAutoBackup.shared.choose(url, app: app)
            }
        case .failure(let error):
            switch picker {
            case .csv: problem = error.localizedDescription
            case .backup: backupProblem = error.localizedDescription
            case .backupFolder: autoBackupProblem = error.localizedDescription
            }
        }
    }

    /// Reads a CSV off the main thread (coordinated, so a file that is only in iCloud Drive is
    /// downloaded first – "Reading…" meanwhile). `received`: another app sent it to Nina; its copy
    /// in Documents/Inbox is removed once read (a file the person picks is never removed, wherever it is).
    private func load(_ url: URL, received: Bool = false) {
        problem = nil
        isReading = true
        Task {
            do {
                let file = try await ImportFileReader.read(url, received: received)
                use(file)
            } catch {
                isReading = false
                AppLog.warning("Import file not read: \(LogText.error(error))", category: "import")
                problem = "Couldn't read \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
    }

    /// One of Nina's files found on the clipboard while this sheet is open (or as it opens).
    private func pickUpPendingPaste() {
        guard let file = app.pendingPaste else { return }
        app.pendingPaste = nil
        use(file)
    }

    /// A CSV opened from Files or Finder while this sheet is open.
    private func pickUpPendingImport() {
        guard let url = app.pendingImport else { return }
        app.pendingImport = nil
        load(url, received: true)
    }

    // MARK: Importing

    private func apply() {
        var summaries: [String] = []
        var settingsUndo: SettingsImportUndo?
        var rowsUndo = ImportRowsUndo()
        let planBefore = app.settings.plan
        // Settings first, then foods, so meals and recipes find foods imported in the same go.
        for preview in previews.sorted(by: { order($0.kind) < order($1.kind) }) where preview.hasChanges(excluding: untickedBody) {
            let applied = preview.apply(app: app, excluding: untickedBody, writeToHealth: offerHealth(preview) && writeToHealth)
            summaries.append(applied.summary)
            if let undo = applied.undo { settingsUndo = undo }
            rowsUndo.merge(applied.rows)
            app.refresh()
        }
        let message = summaries.joined(separator: " · ")
        if settingsUndo != nil || !rowsUndo.isEmpty {
            // One Undo for everything the toast lists: new foods, entries and recipes go to the
            // trash, changed ones get their values back, then the goals, settings and plan are put
            // back and the body records and the weight taken away.
            let model = app
            let rows = rowsUndo
            let settings = settingsUndo
            app.toasts.show(message, symbol: "square.and.arrow.down.fill") { [weak model] in
                guard let store = model?.store else { return }
                rows.undo(store: store)
                if let settings { store.undo(settings) }
            }
        } else {
            app.toasts.show(message, symbol: "square.and.arrow.down.fill")
        }
        onImported?()
        if !app.isSandbox, !app.launch.isDemo,
           NotificationScheduler.shared.shouldOfferCoachReminders(before: planBefore, after: app.settings.plan) {
            askReminders = true // the answer closes the sheet
        } else {
            dismiss()
        }
    }

    private func order(_ kind: ImportKind) -> Int {
        ImportKind.allCases.firstIndex(of: kind) ?? 0
    }

    // MARK: Exporting

    private var isExporting: Binding<Bool> {
        Binding(get: { exportFile != nil }, set: { if !$0 { exportFile = nil } })
    }

    private func export(_ kind: ImportKind) {
        exportName = ImportExports.fileName(kind, app: app)
        exportFile = CSVFile(text: ImportExports.text(kind, app: app))
    }

    private func copyExport(_ kind: ImportKind) {
        ImportClipboard.copy(ImportExports.text(kind, app: app))
        app.toasts.show("\(kind.title) copied", symbol: "doc.on.doc.fill")
    }

    // MARK: Back up and restore

    private var isMovingBackup: Binding<Bool> {
        Binding(get: { backupFolder != nil }, set: { if !$0 { finishBackup() } })
    }

    private func makeBackup() {
        backupProblem = nil
        isBackingUp = true
        let photos = includePhotos
        Task {
            do {
                backupFolder = try await ImportBackupFiles.write(app: app, includePhotos: photos)
            } catch {
                backupProblem = "The backup couldn't be written: \(error.localizedDescription)"
            }
            isBackingUp = false
        }
    }

    private func backupMoved(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            lastBackup = Date().timeIntervalSince1970
            AppLog.info("Backup saved", category: "backup")
            app.toasts.show("Backup saved: \(url.lastPathComponent)", symbol: "externaldrive.fill")
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled { backupProblem = "The backup wasn't saved: \(error.localizedDescription)" }
        }
        finishBackup()
    }

    private func finishBackup() {
        ImportBackupFiles.cleanUp(backupFolder)
        backupFolder = nil
    }

    private func chooseBackup() {
        backupProblem = nil
        picker = .backup
        showFilePicker = true
    }

    private func chooseAutoBackupFolder() {
        autoBackupProblem = nil
        picker = .backupFolder
        showFilePicker = true
    }

    private func readBackup(_ url: URL) {
        guard !restoring.isRunning else { return }
        isBackingUp = true
        restore = nil
        useBackupProfile = false
        Task {
            do {
                let folder = try await Task.detached(priority: .userInitiated) { try ImportBackupFolder(url: url) }.value
                let plan = await ImportRestorePlanning.plan(folder, app: app)
                restore = ImportRestore(folder: folder, plan: plan)
            } catch let error as NinaBackup.ReadError {
                backupProblem = error.message
            } catch {
                backupProblem = "The backup couldn't be read: \(error.localizedDescription)"
            }
            isBackingUp = false
        }
    }

    /// Restore: planned again first (iCloud may have brought some of the backup's records since the
    /// preview), then the missing records are added off the main thread in batches – the photos a
    /// few at a time –, then the goals & plan. One Undo takes it all back.
    private func restoreBackup() {
        guard let restore, !restoring.isRunning else { return }
        backupProblem = nil
        let folder = restore.folder
        let useProfile = useBackupProfile
        let progress = restoring
        progress.start(total: restore.plan.newCount)
        let model = app
        Task {
            let plan = await ImportRestorePlanning.plan(folder, app: model)
            progress.total = plan.newCount
            let added = await ImportRestorePlanning.add(plan, from: folder, app: model, progress: progress)
            let undo = model.store.finishRestore(plan, useBackupProfile: useProfile, added: added)
            model.refresh()
            progress.finish()
            showRestored(undo)
            self.restore = nil
            if added.problem == nil {
                dismiss()
            } else {
                backupProblem = "The restore stopped before the end. What it added stays (Undo in the message takes it back); "
                    + "restore again to add the rest."
            }
        }
    }

    /// "Restored 1,204 records · goals & plan", with Undo when anything changed.
    private func showRestored(_ undo: BackupRestoreUndo) {
        let message = BackupRestorePlan.restoredText(records: undo.added.count, profile: undo.changedProfile,
                                                     missingPhotos: undo.added.missingPhotos)
        guard !undo.isEmpty else {
            app.toasts.show(message, symbol: "clock.arrow.circlepath")
            return
        }
        let model = app
        app.toasts.show(message, symbol: "clock.arrow.circlepath") { [weak model] in
            guard let model else { return }
            model.store.undo(undo)
            model.refresh()
        }
    }
}

/// File → Back Up Nina… (⇧⌘B): Import & Export opens and starts Back Up Everything at once (the
/// folder picker follows), instead of only opening like Import & Export… (⇧⌘I).
@MainActor
enum ImportBackupRequest {
    private static var requestedAt: Date?

    static func request(now: Date = Date()) {
        requestedAt = now
    }

    /// Whether a backup was asked for just now – once (a request the sheet never picked up expires).
    static func take(now: Date = Date()) -> Bool {
        guard let asked = requestedAt else { return false }
        requestedAt = nil
        return now.timeIntervalSince(asked) < 10
    }
}

/// Which files the file picker offers: a CSV, a backup folder to restore, or the folder for the
/// automatic backups.
enum ImportPicker {
    case csv, backup, backupFolder

    var types: [UTType] {
        switch self {
        case .csv: [.commaSeparatedText, .plainText, .text, .tabSeparatedText]
        case .backup, .backupFolder: [.folder]
        }
    }
}

/// Files another app sends to Nina ("Open in Nina", AirDrop, Mail) arrive as copies in
/// Documents/Inbox – which Files shows under On My iPhone → Nina, next to the backups.
enum ImportInbox {
    /// Removes `url` once it is read when it is such a copy (never anything else).
    static func removeCopy(_ url: URL) {
        guard url.isFileURL,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let inbox = documents.appendingPathComponent("Inbox", isDirectory: true).resolvingSymlinksInPath().path(percentEncoded: false)
        let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        guard path.hasPrefix(inbox.hasSuffix("/") ? inbox : inbox + "/") else { return }
        try? FileManager.default.removeItem(at: url)
        AppLog.info("Removed the received copy of an opened file", category: "import")
    }
}

/// When the prompts are made again: another format, or changed data.
struct ImportPromptKey: Hashable {
    let kind: ImportKind
    let version: Int
}

/// The prompts for another AI, with what Nina already has (tags, own foods, recipes, meals and
/// the current settings).
@MainActor
enum ImportPrompts {
    static func setup(app: AppModel) -> String {
        let store = app.store
        let foods = store.foods()
        return SetupPrompt.text(appName: AppInfo.name, currentSettings: ImportExports.settingsText(app), existingTags: tags(foods),
                                existingRecipes: store.recipes().map(\.displayName), existingFoods: ownFoods(foods))
    }

    static func format(_ kind: ImportKind, app: AppModel) -> String {
        let store = app.store
        switch kind {
        case .settings:
            return SettingsCSV.prompt(appName: AppInfo.name, current: ImportExports.settingsText(app))
        case .foods:
            let foods = store.foods()
            return FoodCSV.prompt(appName: AppInfo.name, existingTags: tags(foods), existingFoods: ownFoods(foods)).text
        case .diary:
            return DiaryCSV.prompt(appName: AppInfo.name, mealNames: app.settings.meals.map(\.name)).text
        case .recipes:
            return RecipeCSV.prompt(appName: AppInfo.name, existingNames: store.recipes().map(\.displayName)).text
        case .measurements:
            return BodyHistoryCSV.prompt(appName: AppInfo.name).text
        }
    }

    private static func tags(_ foods: [Food]) -> [String] {
        Array(Set(foods.flatMap(\.tagList))).sorted()
    }

    /// The person's own foods (not personalised catalog foods), most recently changed first.
    private static func ownFoods(_ foods: [Food]) -> [String] {
        foods.filter { $0.catalogID.isEmpty }.sorted { $0.modifiedAt > $1.modifiedAt }.map(\.name)
    }
}

/// One format's export: save as a file, share or copy. iPhone and iPad: one menu. The Mac: the
/// three as bordered buttons in a row, like Copy Prompt and Share above it (a Menu as a row of the
/// grouped form drew as a plain pull-down, in black next to the green buttons, whatever its style).
private struct ImportExportMenu: View {
    @Environment(AppModel.self) private var app
    let kind: ImportKind
    let onSave: () -> Void
    let onCopy: () -> Void

    var body: some View {
        #if os(macOS)
        HStack(spacing: NinaSpace.s) {
            Button(action: onSave) {
                NinaButtonLabel("Export \(kind.title) (CSV)…", symbol: ImportExports.symbol(kind))
            }
            .ninaCardAction()
            ShareLink(item: ImportShareFile(kind: kind, app: app), preview: SharePreview("\(kind.title) (CSV)")) {
                Image(systemName: "square.and.arrow.up")
                    .frame(minWidth: 20, minHeight: 20)
            }
            .buttonStyle(.bordered)
            .tint(NinaColor.accentInk)
            .accessibilityLabel("Share \(kind.title) (CSV)")
            Button(action: onCopy) {
                NinaButtonLabel("Copy CSV", symbol: "doc.on.doc")
            }
            .ninaCardAction()
            Spacer(minLength: 0)
        }
        #else
        Menu {
            Button("Save as File…", systemImage: "doc", action: onSave)
            ShareLink(item: ImportShareFile(kind: kind, app: app), preview: SharePreview("\(kind.title) (CSV)")) {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
            Button("Copy", systemImage: "doc.on.doc", action: onCopy)
        } label: {
            // Icon and title side by side, the title wrapping in its own column at large text (a
            // Label's second line went back under the icon).
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                Image(systemName: ImportExports.symbol(kind))
                    .accessibilityHidden(true)
                Text("Export \(kind.title) (CSV)")
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        #endif
    }
}

/// The preview of a foods, diary, meals & recipes or weight & body file.
private struct ImportRowsPreview: View {
    let preview: ImportPreview
    let offerHealth: Bool
    let addOnly: Bool
    /// Off for the diary under the answer's headline, which already says what it adds.
    let showsSummary: Bool
    @Binding var writeToHealth: Bool
    /// The last preview on iPhone and iPad: the note about Import under its last section.
    var importNote: String? = nil

    /// Diary rows of up to two weeks are shown day by day (an AI's answer, a few days typed
    /// elsewhere); a longer file as a list.
    private var byDay: Bool {
        preview.kind == .diary && !preview.diaryDays.isEmpty && preview.diaryDays.count <= AIPackageRequest.maxDays
    }

    var body: some View {
        Section {
            if showsSummary {
                Text(preview.summary).font(.headline)
            }
            if !byDay {
                ForEach(preview.lines.prefix(preview.visibleLines)) { line in
                    ImportPreviewLine(line: line)
                }
                if preview.lines.count > preview.visibleLines {
                    Text("… and \(preview.lines.count - preview.visibleLines) more").foregroundStyle(.secondary)
                }
            }
            ForEach(preview.skipped.prefix(8), id: \.self) { reason in
                Text(reason).font(NinaFont.note).foregroundStyle(NinaColor.outsideInk)
            }
            if offerHealth {
                Toggle(isOn: $writeToHealth) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Also Write These to Apple Health").info(ImportInfo.healthTitle, ImportInfo.health)
                        Text("\(preview.recentRows == 1 ? "1 row is" : "\(preview.recentRows) rows are") from the last 14 days. Leave it off when they come from another app that already wrote them to Health.")
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Preview · \(preview.kind.title)").info(ImportInfo.previewTitle, infoText)
        } footer: {
            if !byDay, let importNote {
                ImportNoteFooter(text: importNote)
            }
        }
        .ninaRowSurface()
        if byDay {
            ForEach(preview.diaryDays) { day in
                ImportDiaryDaySection(day: day, importNote: day.id == preview.diaryDays.last?.id ? importNote : nil)
            }
        }
    }

    private var infoText: String {
        guard preview.kind == .diary else { return ImportInfo.preview(preview.kind) }
        return addOnly ? ImportInfo.diaryAddOnlyPreview : ImportInfo.diaryPreview
    }
}

/// One day of a diary preview: what it adds (by meal), then one line with what is already there.
private struct ImportDiaryDaySection: View {
    let day: ImportPreview.DiaryDay
    /// The last day of the last preview: the note about Import under it.
    var importNote: String? = nil

    /// Twelve lines a day; the rest as a count.
    private let visible = 12

    var body: some View {
        Section {
            ForEach(day.lines.prefix(visible)) { line in
                ImportPreviewLine(line: line)
            }
            if day.lines.count > visible {
                Text("… and \(day.lines.count - visible) more").foregroundStyle(.secondary)
            }
            if !day.already.isEmpty {
                Label {
                    Text(day.already)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                } icon: {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text(day.title)
                Spacer(minLength: NinaSpace.s)
                Text(day.detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        } footer: {
            if let importNote {
                ImportNoteFooter(text: importNote)
            }
        }
        .ninaRowSurface()
    }
}

/// iPhone and iPad: "Nothing changes until you tap Import. …" with the ⓘ about Undo, as the footer
/// of the last preview's last section.
private struct ImportNoteFooter: View {
    let text: String

    var body: some View {
        Text(text)
            .info(ImportInfo.undoTitle, ImportInfo.undo)
    }
}

/// The file read in: "nina-import.csv · 19 rows" on one line where it fits, else the name (cut in
/// the middle) over "19 rows" – never a line that starts with "·".
private struct ImportLoadedFileLabel: View {
    let file: ImportLoadedFile

    var body: some View {
        Label {
            ViewThatFits(in: .horizontal) {
                Text(file.title)
                    .lineLimit(1)
                VStack(alignment: .leading, spacing: 0) {
                    Text(file.label)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(file.rowsText)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        } icon: {
            Image(systemName: "doc.text")
        }
        .accessibilityElement(children: .combine)
    }
}

/// The answer's headline over its previews, with what add-only means.
/// "Adds 14 entries on 3 days" in bold, the rest under it ("2 already there · 1 not found · 1 new
/// food"), each part whole: a line ends with "·", never starts with it.
private struct ImportAnswerHeadline: View {
    /// `DiaryImportMerge.headlineParts`, the diary's first.
    let parts: [String]
    let addOnly: Bool

    private var rest: [String] { Array(parts.dropFirst()) }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(parts.first ?? "")
                    .font(NinaFont.cardTitle)
                    .fixedSize(horizontal: false, vertical: true)
                if !rest.isEmpty {
                    NinaFlow(spacing: NinaSpace.xs, lineSpacing: NinaSpace.xxs) {
                        ForEach(Array(rest.enumerated()), id: \.offset) { index, part in
                            // The dot stays with its part (a no-break space): wider than a line, a
                            // part wraps inside, still never before its dot.
                            Text(index < rest.count - 1 ? part + "\u{00A0}·" : part)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(parts.joined(separator: ", "))
            if addOnly {
                Label {
                    Text("Only adds to your diary – nothing you logged changes.")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .info(ImportInfo.addOnlyTitle, ImportInfo.addOnly)
                } icon: {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(NinaColor.accent)
                }
            }
        }
        .ninaRowSurface()
    }
}

private struct ImportPreviewLine: View {
    let line: ImportPreview.Line

    private var actionColor: Color {
        if line.action == "new" { return NinaColor.accent }
        return line.warning ? NinaColor.outsideInk : Color.secondary
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(line.title).lineLimit(1)
                if !line.detail.isEmpty {
                    Text(line.detail).font(NinaFont.rowDetail).foregroundStyle(line.warning ? NinaColor.outsideInk : Color.secondary).lineLimit(1)
                }
                if !line.lookups.isEmpty {
                    Text(line.lookups).font(NinaFont.note).foregroundStyle(line.warning ? NinaColor.outsideInk : Color.secondary).lineLimit(3)
                }
            }
            Spacer()
            Text(line.action).font(NinaFont.label).foregroundStyle(actionColor)
        }
    }
}

/// The goals & settings preview: the summary with the orange notes (rows that couldn't be used,
/// checks of what the file says), then one section per group in order – Body · Targets · Day types
/// (3) · Phases (2) · Daily checks · Measuring · Check-in · Long-term goal · Notes · Preferences ·
/// Not supported – with a switch on each of today's body values to leave it out.
private struct ImportSettingsPreview: View {
    let summary: String
    let result: SettingsResult
    let notes: [String]
    @Binding var unticked: Set<String>
    /// The last preview on iPhone and iPad: the note about Import under its last group.
    var importNote: String? = nil

    var body: some View {
        Section {
            Text(summary).font(.headline)
            ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                Text(note).font(NinaFont.note).foregroundStyle(NinaColor.outsideInk)
            }
        } header: {
            Text("Preview · \(ImportKind.settings.title)").info(ImportInfo.previewTitle, ImportInfo.settingsPreview)
        } footer: {
            if result.sections.isEmpty, let importNote {
                ImportNoteFooter(text: importNote)
            }
        }
        .ninaRowSurface()
        ForEach(result.sections) { section in
            ImportSettingsGroup(section: section, unticked: $unticked,
                                importNote: section.id == result.sections.last?.id ? importNote : nil)
        }
    }
}

private struct ImportSettingsGroup: View {
    let section: SettingsSection
    @Binding var unticked: Set<String>
    /// The last group of the last preview: the note about Import, under the group's own note.
    var importNote: String? = nil

    var body: some View {
        Section {
            ForEach(section.changes) { change in
                if isBodyValue(change) {
                    Toggle(isOn: binding(change.key)) {
                        ImportSettingsLine(change: change)
                    }
                } else {
                    ImportSettingsLine(change: change)
                }
            }
        } header: {
            groupHeader
        } footer: {
            if let groupNote, let importNote {
                VStack(alignment: .leading, spacing: NinaSpace.s) {
                    Text(groupNote)
                    ImportNoteFooter(text: importNote)
                }
            } else if let groupNote {
                Text(groupNote)
            } else if let importNote {
                ImportNoteFooter(text: importNote)
            }
        }
        .ninaRowSurface()
    }

    /// What the group's footer says about it, if anything.
    private var groupNote: String? {
        if section.group == .notSupported { return "Nina can't store these yet – they're only listed here." }
        if hasBodyValues { return "Today's body values become your starting point. Switch off any you don't want saved." }
        return nil
    }

    /// The group's title; Body with its switches gets an ⓘ.
    @ViewBuilder
    private var groupHeader: some View {
        if hasBodyValues {
            Text(section.title).info(ImportInfo.bodyValuesTitle, ImportInfo.bodyValues)
        } else {
            Text(section.title)
        }
    }

    /// The body group with today's body values, each with a switch.
    private var hasBodyValues: Bool {
        section.group == .body && section.changes.contains { isBodyValue($0) }
    }

    /// Body fat and tape values: today's baseline records, each one can be left out.
    private func isBodyValue(_ change: SettingsChange) -> Bool {
        change.group == .body && !change.key.isEmpty
    }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding(
            get: { !unticked.contains(key) },
            set: { on in
                if on { unticked.remove(key) } else { unticked.insert(key) }
            }
        )
    }
}

private struct ImportSettingsLine: View {
    let change: SettingsChange

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(change.title).lineLimit(2)
            if !detail.isEmpty {
                Text(detail)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(change.isRemoval ? NinaColor.outsideInk : Color.secondary)
                    .lineLimit(3)
            }
        }
    }

    /// "2,400 → 2,600 kcal", just the new value for something new, "removed".
    private var detail: String {
        if change.group == .notSupported { return "" }
        if change.isRemoval { return "removed" }
        if change.old.isEmpty || change.old == "–" { return change.new }
        return "\(change.old) → \(change.new)"
    }
}

/// Paste for the AI's answer or a file's text. iPhone and iPad: the system's Paste button while
/// the clipboard holds text (it pastes without asking "Allow Paste?"); with nothing to paste a
/// dimmed Paste like Choose File… beside it – the system button's own disabled look (white on
/// pale green) is hard to read. Only the kind of content is looked at, which never asks to paste.
struct ImportPasteButton: View {
    let onPaste: @MainActor ([String]) -> Void

    #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
    @State private var canPaste = false
    #endif

    var body: some View {
        #if os(iOS)
        Group {
            if canPaste {
                systemButton
            } else {
                // A plain icon-and-title label: a list row tints a `Label`'s icon with the
                // accent, so the dimmed Paste had a green icon beside a grey title.
                Button {} label: {
                    NinaButtonLabel("Paste", symbol: "doc.on.clipboard")
                        .importPairHeight()
                }
                .ninaCardAction()
                .disabled(true)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
        #else
        systemButton
        #endif
    }

    private var systemButton: some View {
        PasteButton(payloadType: String.self) { strings in
            Task { @MainActor in onPaste(strings) }
        }
        .labelStyle(.titleAndIcon)
        .buttonBorderShape(.capsule)
        .tint(NinaColor.actionFill)
    }

    #if os(iOS)
    private func refresh() {
        canPaste = UIPasteboard.general.hasStrings
    }
    #endif
}

private extension View {
    /// iPhone and iPad: a button label that fills its row's height, so Paste and Choose File… side
    /// by side are one height (where the row isn't fixed to its height, the label keeps its own).
    /// The Mac keeps its buttons' own height.
    @ViewBuilder
    func importPairHeight() -> some View {
        #if os(iOS)
        self.frame(maxHeight: .infinity)
        #else
        self
        #endif
    }
}
