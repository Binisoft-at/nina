import SwiftUI
import BinisoftKit
import NinaCore

/// The testing notes: waiting ones first, then those sent in the last 30 days; send them all to
/// Claude (when set up), as a zip, as text with pictures, or as text.
struct TestingNotesView: View {
    @Environment(AppModel.self) private var app
    let store: TestingNotesStore
    /// Opens a new note about Nina's screen (nil: no New Note button – the editor is already behind).
    var onNewNote: (() -> Void)? = nil
    var onClose: (() -> Void)? = nil

    @State private var inbox = TestingInboxSettings.shared
    @State private var editing: TestingDraft?
    @State private var removed: [TestingNote] = []
    @State private var sending = false
    @State private var outcome: Outcome?
    @State private var showsSetup = false
    #if os(iOS)
    @State private var sharing: SharePack?
    #endif

    enum Outcome: Equatable {
        case sent(link: String?, leftOut: [String])
        case copied
        case failed(String)
    }

    #if os(iOS)
    struct SharePack: Identifiable {
        let id = UUID()
        let notes: [TestingNote]
        let text: String
        let files: [URL]
    }
    #endif

    private var waiting: [TestingNote] { store.waiting }
    private var sent: [TestingNote] { store.notebook.sentNotes }

    var body: some View {
        List {
            if let outcome {
                Section { outcomeRow(outcome) }
                    .ninaRowSurface()
            }
            if !waiting.isEmpty {
                Section {
                    ForEach(waiting) { note in
                        row(note)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    remove([note.id])
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .ninaFillTint()
                            }
                    }
                } header: {
                    Text("Waiting · \(TestingNotebook.countText(waiting))")
                } footer: {
                    Text(inbox.isSetUp
                         ? "Send to Claude puts them straight into the chat. Or share them as a file or text and paste them there."
                         : "Share them as a file or as text and paste them into the chat with Claude.")
                }
                .ninaRowSurface()
            }
            if !sent.isEmpty {
                Section {
                    ForEach(sent) { note in
                        row(note)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    remove([note.id])
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .ninaFillTint()
                                Button {
                                    store.markWaiting([note.id])
                                } label: {
                                    Label("Send Again", systemImage: "arrow.uturn.backward")
                                }
                                .ninaFillTint()
                            }
                            .contextMenu {
                                Button("Send Again", systemImage: "arrow.uturn.backward") { store.markWaiting([note.id]) }
                            }
                    }
                } header: {
                    Text("Sent")
                } footer: {
                    Text("Sent notes go after 30 days.")
                }
                .ninaRowSurface()
            }
        }
        .ninaListSurface()
        .overlay {
            if waiting.isEmpty && sent.isEmpty {
                NinaEmptyState("No testing notes yet",
                               message: buttonHint,
                               art: .symbol("text.bubble"),
                               primary: onNewNote.map { action in NinaEmptyAction("New Note", symbol: "plus", action: action) })
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: NinaSpace.s) {
                if !removed.isEmpty { undoBar }
                if !waiting.isEmpty { sendBar }
            }
            .padding(.horizontal, NinaSpace.l)
            .padding(.bottom, NinaSpace.s)
        }
        .navigationTitle("Testing Notes")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", action: onClose)
                }
            }
            if let onNewNote {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Note", systemImage: "square.and.pencil", action: onNewNote)
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Sending to Claude…", systemImage: "paperplane") { showsSetup = true }
            }
        }
        .sheet(item: $editing) { draft in
            TestingNoteEditor(draft: draft, store: store) { editing = nil }
                .environment(app)
        }
        .sheet(isPresented: $showsSetup) {
            NavigationStack {
                TestingInboxSetupView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsSetup = false }
                                .ninaConfirmTint()
                        }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 480, minHeight: 560)
            #endif
        }
        #if os(iOS)
        .sheet(item: $sharing) { pack in
            TestingShareSheet(text: pack.text, files: pack.files) { completed in
                if completed { store.markSent(pack.notes.map(\.id), at: Date()) }
                sharing = nil
            }
            .presentationDetents([.medium, .large])
        }
        #endif
        .onAppear { store.prepare() }
    }

    private var buttonHint: String {
        #if os(macOS)
        return "Help → Add Testing Note… (⌃⌘N) writes one about the screen you're on, with a picture of it."
        #else
        return "Tap the floating note button to write one about the screen you're on – Nina adds a picture of it. Long-press it for this list."
        #endif
    }

    // MARK: Rows

    private func row(_ note: TestingNote) -> some View {
        Button {
            editing = TestingDraft(note: note, isNew: false)
        } label: {
            HStack(alignment: .top, spacing: NinaSpace.m) {
                if let first = note.attachments.first {
                    TestingThumbnail(attachment: first, store: store, side: 52)
                        .overlay(alignment: .bottomTrailing) {
                            if note.attachments.count > 1 {
                                Text("\(note.attachments.count)")
                                    .font(NinaFont.micro)
                                    .padding(.horizontal, NinaSpace.xs)
                                    .background(.thinMaterial, in: Capsule())
                                    .padding(NinaSpace.xxs)
                            }
                        }
                }
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text(note.title(maxCharacters: 120))
                        .font(NinaFont.row)
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    Text(detail(note))
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(note.isWaiting ? 1 : 0.7)
    }

    private func detail(_ note: TestingNote) -> String {
        let time = note.created.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        if let sent = note.sent {
            return "\(note.context.screen) · \(time) · sent \(sent.formatted(.relative(presentation: .named)))"
        }
        return "\(note.context.screen) · \(time)"
    }

    // MARK: Sending

    private var sendBar: some View {
        HStack(spacing: NinaSpace.s) {
            if inbox.isSetUp {
                Button {
                    Task { await sendToClaude() }
                } label: {
                    if sending {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Send to Claude", systemImage: "paperplane.fill")
                            .frame(maxWidth: .infinity)
                    }
                }
                .ninaPrimaryAction()
                .disabled(sending)
            }
            Menu {
                ShareLink(item: TestingNotesShareFile(notes: waiting, store: store),
                          preview: SharePreview(TestingReport.zipName(appName: AppInfo.name, date: Date(), timeZone: .current))) {
                    Label("Export as File (zip)", systemImage: "doc.zipper")
                }
                #if os(iOS)
                Button("Share Text & Pictures", systemImage: "square.and.arrow.up") {
                    sharing = SharePack(notes: waiting, text: TestingExport.sharedText(waiting),
                                        files: TestingExport.sharedFiles(waiting, store: store))
                }
                #endif
                Button("Copy Text", systemImage: "doc.on.doc") {
                    TestingExport.copyText(waiting, store: store)
                    outcome = .copied
                }
                if !inbox.isSetUp {
                    Divider()
                    Button("Set Up Send to Claude…", systemImage: "paperplane") { showsSetup = true }
                }
            } label: {
                Label(inbox.isSetUp ? "More" : "Send…", systemImage: inbox.isSetUp ? "ellipsis" : "square.and.arrow.up")
                    .frame(maxWidth: inbox.isSetUp ? nil : .infinity)
            }
            .modifier(SendMenuStyle(isPrimary: !inbox.isSetUp))
            .disabled(sending)
        }
    }

    private func sendToClaude() async {
        sending = true
        defer { sending = false }
        let notes = waiting
        do {
            let log = AppLog.exportText(appName: AppInfo.name, mode: app.mode)
            let result = try await TestingInboxSender.send(notes, store: store, settings: inbox, log: log)
            outcome = .sent(link: result.commentURL, leftOut: result.leftOut)
        } catch let problem as GitHubInbox.Problem {
            outcome = .failed(problem.message)
        } catch {
            AppLog.error("Test notes not sent (error \((error as NSError).code))", category: "testing")
            outcome = .failed(GitHubInbox.Problem.unexpected(error.localizedDescription).message)
        }
    }

    @ViewBuilder
    private func outcomeRow(_ outcome: Outcome) -> some View {
        switch outcome {
        case .sent(let link, let leftOut):
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Label("Sent to Claude", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(NinaColor.accentInk)
                    .font(NinaFont.row)
                if !leftOut.isEmpty {
                    Text("Too large to send: \(leftOut.joined(separator: ", ")). Export as a file for these.")
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                }
                if let link, let url = URL(string: link) {
                    Link("Open on GitHub", destination: url)
                        .font(NinaFont.rowDetail)
                }
            }
        case .copied:
            Label("Copied – paste it into the chat with Claude", systemImage: "doc.on.clipboard")
                .font(NinaFont.row)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(NinaFont.rowDetail)
                .foregroundStyle(NinaColor.alertInk)
        }
    }

    // MARK: Removing

    private var undoBar: some View {
        HStack {
            Text(removed.count == 1 ? "Note deleted" : "\(removed.count) notes deleted")
                .font(NinaFont.rowDetail)
            Spacer()
            Button("Undo") {
                store.restore(removed)
                removed = []
            }
            .font(NinaFont.label)
        }
        .padding(.horizontal, NinaSpace.l)
        .padding(.vertical, NinaSpace.m)
        .background(.regularMaterial, in: Capsule())
        .sensoryFeedback(NinaHaptic.undo, trigger: removed.isEmpty)
    }

    private func remove(_ ids: Set<UUID>) {
        removed = store.remove(ids)
        let token = removed.map(\.id)
        Task {
            try? await Task.sleep(for: .seconds(8))
            if removed.map(\.id) == token { removed = [] }
        }
    }
}

/// The send menu: the main button when Send to Claude isn't set up, else a quiet one beside it.
private struct SendMenuStyle: ViewModifier {
    let isPrimary: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isPrimary {
            content.ninaPrimaryAction()
        } else {
            content.ninaSecondaryAction()
        }
    }
}
