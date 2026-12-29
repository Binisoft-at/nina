import SwiftUI
import BinisoftKit
import NinaCore

/// Settings → Testing (TestFlight builds, or while notes are kept): the floating button, the notes,
/// and sending them to Claude.
struct TestingSettingsSection: View {
    @Environment(AppModel.self) private var app
    @State private var session = TestingSession.shared
    @State private var inbox = TestingInboxSettings.shared

    var body: some View {
        let store = TestingNotesStore.current(app)
        if app.offersTestingNotes || !store.notebook.notes.isEmpty {
            Section {
                #if os(iOS)
                Toggle(isOn: $session.showsButton) {
                    SettingsTileRow("Testing Button", symbol: "text.bubble.fill", hue: .app,
                                    detail: "Floats above Nina – drag it to the side you like")
                }
                #endif
                NavigationLink {
                    TestingNotesView(store: store, onNewNote: newNoteAction)
                } label: {
                    SettingsTileRow("Testing Notes", symbol: "list.bullet.clipboard", hue: .app,
                                    value: store.waiting.isEmpty ? nil : "\(store.waiting.count) waiting")
                }
                NavigationLink {
                    TestingInboxSetupView()
                } label: {
                    SettingsTileRow("Send to Claude", symbol: "paperplane.fill", hue: .app,
                                    value: inbox.isSetUp ? "On" : "Off")
                }
            } header: {
                Text("Testing")
            } footer: {
                Text("Only in test builds. Notes, screenshots and videos stay on this device until you send them.")
            }
            .ninaRowSurface()
            .onAppear { store.prepare() }
        }
    }

    private var newNoteAction: (() -> Void)? {
        #if os(iOS)
        return { TestingOverlay.startNote(app: app) }
        #else
        return nil
        #endif
    }
}

/// Sending testing notes straight into the chat with Claude: the private repository all Binisoft
/// apps share (Binisoft-at/test-notes) and one token for it – saved once for every app.
struct TestingInboxSetupView: View {
    @State private var inbox = TestingInboxSettings.shared
    @State private var repository = GitHubInbox.defaultRepository
    @State private var token = ""
    @State private var checking = false
    @State private var status: Status?
    @State private var asksDisconnect = false

    enum Status: Equatable {
        case ready(String)
        case problem(String)
    }

    var body: some View {
        Form {
            Section {
                Text("Nina puts your notes, screenshots and videos into the private test-notes repository on GitHub and writes them as a comment there. Claude follows it and gets each sending in Nina's chat, as if you'd typed it.")
                    .font(NinaFont.rowDetail)
            }
            .ninaRowSurface()

            if inbox.hasToken {
                Section {
                    LabeledContent("Repository", value: inbox.repositoryText)
                    LabeledContent("Token", value: "Saved")
                    Button("Disconnect All Apps…", role: .destructive) { asksDisconnect = true }
                } header: {
                    Text("Connected")
                } footer: {
                    Text("One token for all Binisoft apps, in your iCloud Keychain. Disconnecting here disconnects every app on every device.")
                }
                .ninaRowSurface()
            } else {
                Section {
                    TextField("owner/repository", text: $repository)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                    if GitHubInbox.Repository(parsing: repository) == nil {
                        Text("Write it as owner/name: \(GitHubInbox.defaultRepository).")
                            .font(NinaFont.note)
                            .foregroundStyle(NinaColor.alertInk)
                    }
                    SecureField("github_pat_…", text: $token)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    Button("Save for All Apps") {
                        if inbox.save(repository: repository, token: token) {
                            token = ""
                            Task { await check() }
                        } else {
                            status = .problem("The token couldn't be saved in the Keychain. Restart the device and try again.")
                        }
                    }
                    .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty || GitHubInbox.Repository(parsing: repository) == nil)
                } header: {
                    Text("Repository and token")
                } footer: {
                    VStack(alignment: .leading, spacing: NinaSpace.xs) {
                        Text("Make a fine-grained token on github.com: Resource owner Binisoft-at, Repository access only test-notes, Permissions Contents and Pull requests – Read and write. Saved once, every Binisoft app uses it (iCloud Keychain).")
                        if let url = URL(string: GitHubInbox.newTokenPage) {
                            Link("Open the token page", destination: url)
                        }
                    }
                }
                .ninaRowSurface()
            }

            Section {
                Button {
                    Task { await check() }
                } label: {
                    HStack {
                        Text("Check Connection")
                        Spacer()
                        if checking { ProgressView() }
                    }
                }
                .disabled(!inbox.isSetUp || checking)
                if let status {
                    switch status {
                    case .ready(let text):
                        Label(text, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(NinaColor.accentInk)
                    case .problem(let text):
                        Label(text, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(NinaColor.alertInk)
                        if let url = URL(string: GitHubInbox.newTokenPage) {
                            Link("Make a new token", destination: url)
                        }
                    }
                }
                if let last = inbox.lastSent {
                    LabeledContent("Last sent", value: last.formatted(date: .abbreviated, time: .shortened))
                    if let link = inbox.lastLink, let url = URL(string: link) {
                        Link("Open the last sending on GitHub", destination: url)
                    }
                }
            }
            .ninaRowSurface()
        }
        .ninaListSurface()
        .navigationTitle("Send to Claude")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear { inbox.refresh() }
        .confirmationDialog("Disconnect all Binisoft apps?", isPresented: $asksDisconnect, titleVisibility: .visible) {
            Button("Disconnect All Apps", role: .destructive) {
                inbox.disconnect()
                status = nil
            }
        } message: {
            Text("The token is shared: Nina, Hera and the other Binisoft apps stop sending test notes on all your devices until a token is saved again.")
        }
    }

    private func check() async {
        guard let credential = TestingInboxKeychain.read(), let repository = credential.parsedRepository else { return }
        checking = true
        defer { checking = false }
        do {
            _ = try await TestingInboxSender.check(repository, token: credential.token)
            status = .ready("Ready – \(repository.fullName) is private and the token may write.")
        } catch let problem as GitHubInbox.Problem {
            status = .problem(problem.message)
        } catch {
            status = .problem(GitHubInbox.Problem.unexpected(error.localizedDescription).message)
        }
    }
}

#if os(macOS)
/// Settings → Data → Testing on the Mac: the notes open in their own window (with Send to Claude in
/// its toolbar).
struct TestingMacSettingsSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var inbox = TestingInboxSettings.shared

    var body: some View {
        let store = TestingNotesStore.current(app)
        if app.offersTestingNotes || !store.notebook.notes.isEmpty {
            Section {
                Button {
                    openWindow(id: TestingNotesWindow.id)
                } label: {
                    SettingsTileRow("Testing Notes", symbol: "list.bullet.clipboard", hue: .app,
                                    value: store.waiting.isEmpty ? nil : "\(store.waiting.count) waiting", trailing: .chevron)
                }
                .settingsRowButton()
                LabeledContent("Send to Claude", value: inbox.isSetUp ? "On" : "Off")
            } header: {
                Text("Testing")
            } footer: {
                Text("Only in test builds. Help → Add Testing Note… (⌃⌘N) writes a note about the main window, with a picture of it. Notes stay on this Mac until you send them.")
            }
            .onAppear { store.prepare() }
        }
    }
}

/// The Mac's Testing Notes window (Help → Testing Notes, Help → Add Testing Note…): the list, and the
/// editor as a sheet on it.
struct TestingNotesWindow: View {
    static let id = "testing-notes"

    @Environment(AppModel.self) private var app
    @State private var session = TestingSession.shared

    var body: some View {
        let store = TestingNotesStore.current(app)
        NavigationStack {
            TestingNotesView(store: store, onNewNote: {
                session.startNote(app: app, screens: TestingCapture.screens())
            })
        }
        .frame(minWidth: 440, minHeight: 480)
        .sheet(item: $session.draft) { draft in
            TestingNoteEditor(draft: draft, store: store) { session.draft = nil }
                .environment(app)
        }
    }
}
#endif
