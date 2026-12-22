import SwiftUI
import BinisoftKit
import NinaCore

/// All chats on this device, newest first: tap one to open it, swipe (or the context menu) to
/// delete it. Chats never leave the device.
struct AIChatHistory: View {
    let ask: AskNina

    @Environment(\.dismiss) private var dismiss
    @State private var deleting: AIChatSummary?

    var body: some View {
        NavigationStack {
            List {
                if ask.chats.isEmpty {
                    Text("No chats yet.")
                        .foregroundStyle(.secondary)
                        .ninaRowSurface()
                } else {
                    Section {
                        ForEach(ask.chats, id: \.id) { summary in
                            Button {
                                ask.open(summary.id)
                                dismiss()
                            } label: {
                                row(summary)
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Delete", role: .destructive) { deleting = summary }
                            }
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = summary }
                            }
                        }
                    } footer: {
                        Text("Chats are kept on this \(AIPackageText.device) only. What you confirmed in a chat stays in your diary when you delete it.")
                    }
                    .ninaRowSurface()
                }
            }
            .ninaListSurface()
            .navigationTitle("Chats")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .ninaConfirmTint()
                }
            }
            .confirmationDialog("Delete this chat?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { summary in
                Button("Delete Chat", role: .destructive) {
                    ask.delete(summary.id)
                    deleting = nil
                }
                Button("Cancel", role: .cancel) { deleting = nil }
            } message: { summary in
                Text("“\(summary.title)” goes for good.")
            }
        }
        .sheetFrame(minWidth: 460, minHeight: 480)
    }

    private func row(_ summary: AIChatSummary) -> some View {
        HStack(spacing: NinaSpace.m) {
            Image(systemName: summary.id == ask.chat.id ? "bubble.left.and.text.bubble.right.fill" : "bubble.left.and.text.bubble.right")
                .foregroundStyle(NinaColor.accent)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(summary.title.isEmpty ? "Chat" : summary.title)
                    .font(NinaFont.row)
                    .lineLimit(2)
                Text(summary.updated.formatted(.relative(presentation: .named)))
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
