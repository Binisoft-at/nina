import SwiftUI
import BinisoftKit
import NinaCore

/// Settings → AI → What Nina Remembers (Build 85): the short notes Ask Nina keeps between chats
/// (NinaCore `AIMemory`, this device only). Swipe (or the context menu) deletes one note, Forget
/// All every note after a confirmation; both show a toast with Undo. Nina adds and changes notes in
/// a chat (`remember`, `forget`) – the person only deletes here.
struct AIMemoryList: View {
    let ask: AskNina

    @Environment(AppModel.self) private var app
    @State private var confirmForgetAll = false

    var body: some View {
        let memory = ask.memory
        List {
            if memory.isEmpty {
                Section {
                    Text("No notes yet.")
                        .foregroundStyle(.secondary)
                } footer: {
                    Text(Self.emptyFooter)
                }
                .ninaRowSurface()
            } else {
                Section {
                    ForEach(memory.notes, id: \.id) { note in
                        row(note)
                            .swipeActions {
                                Button("Delete", role: .destructive) { delete(note) }
                            }
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) { delete(note) }
                            }
                    }
                } footer: {
                    Text(Self.footer)
                }
                .ninaRowSurface()
                Section {
                    Button("Forget All", role: .destructive) { confirmForgetAll = true }
                        .disabled(ask.isDemo)
                        #if os(macOS)
                        // As Delete Chat History: red on the Mac's bordered button too.
                        .tint(NinaColor.alertInk)
                        .foregroundStyle(NinaColor.alertInk)
                        #endif
                }
                .ninaRowSurface()
            }
        }
        .ninaListSurface()
        .navigationTitle("What Nina Remembers")
        .inlineNavigationTitle()
        .confirmationDialog("Forget every note?", isPresented: $confirmForgetAll, titleVisibility: .visible) {
            Button("Forget All", role: .destructive) { forgetAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nina starts the next chat without these notes. Your chats and your diary stay.")
        }
        .onAppear { ask.loadIfNeeded(today: app.today) }
    }

    private func row(_ note: AIMemory.Note) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
            Image(systemName: note.kind.symbol)
                .foregroundStyle(NinaColor.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(note.text)
                    .font(NinaFont.row)
                    .fixedSize(horizontal: false, vertical: true)
                Text(note.kind.title + " · " + (note.changed ?? note.added).formatted(date: .abbreviated, time: .omitted))
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func delete(_ note: AIMemory.Note) {
        guard let before = ask.deleteNote(note.id) else { return }
        app.toasts.show("Note deleted", symbol: "trash") { ask.restoreMemory(before) }
    }

    private func forgetAll() {
        guard let before = ask.deleteAllNotes() else { return }
        app.toasts.show("Nina forgot every note", symbol: "trash") { ask.restoreMemory(before) }
    }

    static let footer = "Nina keeps these short notes between chats – your goals in your words, what you like and "
        + "don't eat, your routines, how you want her to log. She adds and updates them in a chat; tell her to forget "
        + "one, or delete it here. Kept on this device only, never with Apple Health values."
    static let emptyFooter = "When you tell Nina something lasting in a chat – a goal, a food you don't eat, a routine – "
        + "she can note it here and use it in later chats. Kept on this device only."
}
