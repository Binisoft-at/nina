import SwiftUI
import BinisoftKit
import NinaCore

// The AI Package as a timeline (round 6): three numbered steps joined by a line – done ✓ in
// `actionFill`, the current one with an accent ring, the next ones grey – each with its content
// on a card; step 1 shows the photos and notes as a grid of square tiles with their kind as a
// badge; a tap opens a small sheet to change the kind and the note, or to remove it.

/// Where a step of the AI Package stands.
enum AIPackageStepState: Equatable {
    case done, current, upcoming

    /// For VoiceOver.
    var spoken: String {
        switch self {
        case .done: "done"
        case .current: "current step"
        case .upcoming: "next"
        }
    }

    static func of(_ index: Int, current: Int) -> AIPackageStepState {
        index < current ? .done : (index == current ? .current : .upcoming)
    }
}

/// A numbered circle: ✓ on `actionFill` when done, the number in an accent ring when current,
/// a grey ring for what comes later.
struct AIPackageStepMarker: View {
    let number: Int
    let state: AIPackageStepState

    static let size: CGFloat = 28

    var body: some View {
        ZStack {
            switch state {
            case .done:
                Circle().fill(NinaColor.actionFill)
                Image(systemName: "checkmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.white)
            case .current:
                Circle().strokeBorder(NinaColor.accent, lineWidth: 2.5)
                Text("\(number)")
                    .font(NinaFont.metricXS)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(NinaColor.accent)
            case .upcoming:
                Circle().strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1.5)
                Text("\(number)")
                    .font(NinaFont.metricXS)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: Self.size, height: Self.size)
        // The disc keeps its size, so its glyph stops growing where it would spill over (the ✓ at
        // the large text sizes); the step's title next to it still grows.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }
}

/// One step of the timeline: the marker, the title with its ⓘ, the content on a card, and the line
/// down to the next step.
struct AIPackageStep<Content: View>: View {
    let number: Int
    let title: String
    let state: AIPackageStepState
    let info: NinaInfo
    let isLast: Bool
    let content: Content

    init(number: Int, title: String, state: AIPackageStepState, info: NinaInfo, isLast: Bool = false,
         @ViewBuilder content: () -> Content) {
        self.number = number
        self.title = title
        self.state = state
        self.info = info
        self.isLast = isLast
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.m) {
            AIPackageStepMarker(number: number, state: state)
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                Text(title)
                    .font(NinaFont.cardTitle)
                    .foregroundStyle(state == .upcoming ? Color.secondary : Color.primary)
                    .accessibilityLabel("Step \(number), \(title), \(state.spoken)")
                    .accessibilityAddTraits(.isHeader)
                    .info(info.title, info.text)
                    .frame(minHeight: AIPackageStepMarker.size)
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ninaCard()
            }
            .padding(.bottom, isLast ? 0 : NinaSpace.xxl)
        }
        .background(alignment: .topLeading) {
            if !isLast {
                Rectangle()
                    .fill(state == .done ? NinaColor.actionFill : Color.secondary.opacity(0.25))
                    .frame(width: 2)
                    .padding(.top, AIPackageStepMarker.size + NinaSpace.xs)
                    .padding(.bottom, NinaSpace.xs)
                    .padding(.leading, AIPackageStepMarker.size / 2 - 1)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A photo or note in the grid: a square with the photo (or the note's words) and the kind as a
/// badge; the note under a photo. A tap opens the edit sheet.
struct AIPackageTile: View {
    let item: AIPackageItem
    let thumbnail: URL?
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                square
                if item.hasPhoto, !note.isEmpty {
                    Text(note)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityHint("Change its kind or note")
    }

    private var note: String { item.note.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var square: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { face }
            .clipShape(.rect(cornerRadius: NinaRadius.inner, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                kindBadge
                    .padding(6)
            }
    }

    @ViewBuilder
    private var face: some View {
        if item.hasPhoto {
            AIPackageThumbnail(item: item, url: thumbnail)
        } else {
            ZStack(alignment: .topLeading) {
                NinaColor.inner
                // The bottom stays free for the kind badge: the words end above it, not under it.
                Text(note.isEmpty ? "Empty note" : note)
                    .font(NinaFont.note)
                    .foregroundStyle(note.isEmpty ? Color.secondary : Color.primary)
                    .lineLimit(6)
                    .padding([.horizontal, .top], NinaSpace.s)
                    .padding(.bottom, NinaSpace.xxxl)
            }
        }
    }

    /// "Label", "Food", "Recipe", "Usual meal" with its symbol; only the symbol at the accessibility
    /// sizes and where the word doesn't fit the tile (no "Usual…").
    private var kindBadge: some View {
        ViewThatFits(in: .horizontal) {
            badge(showsTitle: !typeSize.isAccessibilitySize)
            badge(showsTitle: false)
        }
    }

    private func badge(showsTitle: Bool) -> some View {
        Label(AIPackageText.shortTitle(item.kind), systemImage: AIPackageText.symbol(item.kind))
            .labelStyle(BadgeLabelStyle(showsTitle: showsTitle))
            .lineLimit(1)
            .font(NinaFont.label)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.6), in: Capsule())
    }

    private var spoken: String {
        let kind = item.kind.title
        let what = item.hasPhoto ? "\(kind) photo" : "\(kind) note"
        return note.isEmpty ? what : "\(what): \(note)"
    }
}

/// Title and icon, or the icon alone.
private struct BadgeLabelStyle: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            if showsTitle {
                configuration.title
                    .lineLimit(1)
            }
        }
    }
}

/// The photo or note being edited (the edit sheet's item).
struct AIPackageEdit: Identifiable {
    let id: UUID
}

/// A photo or note: its kind as chips, its note, and Remove (with Undo in the message). Changes
/// are saved as they are made.
struct AIPackageItemSheet: View {
    let store: AIPackageStore
    let id: UUID
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let item = store.items.first(where: { $0.id == id }) {
                    form(item)
                } else {
                    Color.clear
                }
            }
            .navigationTitle("Photo or Note")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .ninaConfirmTint()
                }
            }
        }
        .sheetFrame(minWidth: 460, minHeight: 460)
        .presentationDetents([.medium, .large])
    }

    private func form(_ item: AIPackageItem) -> some View {
        Form {
            if item.hasPhoto {
                Section {
                    AIPackageThumbnail(item: item, url: store.thumbnailURL(item.id))
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxHeight: 200)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            Section {
                NinaFlow {
                    ForEach(AIPackageKind.allCases) { (kind: AIPackageKind) in
                        FilterChip(kind.title, symbol: AIPackageText.symbol(kind), isOn: item.kind == kind) {
                            store.setKind(kind, for: id)
                        }
                    }
                }
            } header: {
                Text("Kind")
            } footer: {
                Text(AIPackageText.kindHint(item.kind))
            }
            .ninaRowSurface()
            Section("Note") {
                TextField("Note", text: noteBinding(item), prompt: Text("What is it? Amounts?"), axis: .vertical)
                    .lineLimit(3...8)
            }
            .ninaRowSurface()
            Section {
                Button("Remove", systemImage: "trash", role: .destructive) {
                    dismiss()
                    onRemove()
                }
            }
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
    }

    private func noteBinding(_ item: AIPackageItem) -> Binding<String> {
        let store = self.store
        let id = self.id
        return Binding(get: { store.items.first { $0.id == id }?.note ?? item.note },
                       set: { (text: String) in store.setNote(text, for: id) })
    }
}

extension AIPackageText {
    /// The badge on a tile: "Label", "Food", "Recipe", "Usual meal".
    static func shortTitle(_ kind: AIPackageKind) -> String {
        switch kind {
        case .label: "Label"
        default: kind.title
        }
    }

    /// What the AI makes of each kind (the edit sheet).
    static func kindHint(_ kind: AIPackageKind) -> String {
        switch kind {
        case .food: "A food: the AI finds or adds it with its values."
        case .label: "A nutrition label: the AI copies its values per 100 g."
        case .recipe: "A recipe: the AI adds it with its ingredients and portions."
        case .meal: "Something you eat again and again: the AI makes it a saved meal with these amounts."
        }
    }

    /// The current step's title in the header.
    static func stepTitle(_ index: Int) -> String {
        switch index {
        case 0: "Ask and Add"
        case 1: "Download the Package"
        default: "Import the Answer"
        }
    }
}
