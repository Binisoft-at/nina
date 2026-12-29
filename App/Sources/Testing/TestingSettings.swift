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

/// Sending testing notes straight into the chat with Claude: a private GitHub repository and a
/// token for it, kept on this device.
struct TestingInboxSetupView: View {
    @State private var inbox = TestingInboxSettings.shared
    @State private var token = ""
    @State private var checking = false
    @State private var status: Status?

    enum Status: Equatable {
        case ready(String)
        case problem(String)
    }

    var body: some View {
        Form {
            Section {
                Text("Nina puts your notes, screenshots and videos into a private GitHub repository and writes them as a comment there. Claude follows that repository and gets each sending in the chat, as if you'd typed it.")
                    .font(NinaFont.rowDetail)
            }
            .ninaRowSurface()

            Section {
                TextField("owner/repository", text: $inbox.repositoryText)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                if !inbox.repositoryText.isEmpty && inbox.repository == nil {
                    Text("Write it as owner/name, for example Binisoft-at/nina-testing.")
                        .font(NinaFont.note)
                        .foregroundStyle(NinaColor.alertInk)
                }
            } header: {
                Text("Private repository")
            } footer: {
                Text("Claude tells you which one – it has to be private.")
            }
            .ninaRowSurface()

            Section {
                if inbox.hasToken {
                    LabeledContent("Token", value: "Saved on this device")
                    Button("Remove Token", role: .destructive) {
                        inbox.removeToken()
                        status = nil
                    }
                } else {
                    SecureField("github_pat_…", text: $token)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    Button("Save Token") {
                        if inbox.saveToken(token) {
                            token = ""
                            Task { await check() }
                        } else {
                            status = .problem("The token couldn't be saved in the Keychain. Restart the device and try again.")
                        }
                    }
                    .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("GitHub token")
            } footer: {
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    Text("On github.com: Settings → Developer settings → Fine-grained tokens → Generate new token. Repository access: only this repository. Permissions: Contents and Pull requests – Read and write.")
                    if let url = URL(string: "https://github.com/settings/personal-access-tokens/new") {
                        Link("Open the token page", destination: url)
                    }
                    Text("The token stays in this device's Keychain – never in iCloud, never in a backup.")
                }
            }
            .ninaRowSurface()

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
    }

    private func check() async {
        guard let repository = inbox.repository, let token = TestingInboxKeychain.read() else { return }
        checking = true
        defer { checking = false }
        do {
            _ = try await TestingInboxSender.check(repository, token: token)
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
