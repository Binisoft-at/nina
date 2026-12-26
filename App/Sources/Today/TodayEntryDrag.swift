import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore
#if os(macOS)
import AppKit
#endif

// Dragging diary entries: onto a meal (MealSection) or a day of the week strip (WeekStripDay).
// A drag carries the entry's id in Nina's own type, which only Nina reads, and a readable line
// for any other app – dropped into Notes or Mail it is "Banana · 105 kcal", not an id.

extension UTType {
    /// Nina's diary entry in a drag ("at.binisoft.nina.diary-entry"). Declared as an exported type
    /// in Config/iOS/Info.plist and Config/macOS/Info.plist (`UTExportedTypeDeclarations`, built
    /// from APP_BUNDLE_ID): a type made with `exportedAs` must be declared by the app.
    static let ninaDiaryEntry = UTType(exportedAs: NinaEntryDrag.typeIdentifier, conformingTo: .data)
}

/// One dragged diary entry – or a logged saved meal's row (build 85): all its foods at once.
struct NinaEntryDrag: Codable, Transferable {
    let id: UUID
    /// The other foods of a saved meal's row (nil for one entry; optional, so an older drag reads).
    var more: [UUID]? = nil
    /// "Banana · 105 kcal" – what other apps get.
    let text: String

    init(entry: LogEntry) {
        id = entry.uuid
        text = "\(entry.displayName) · \(Fmt.energy(entry.energy))"
    }

    /// A saved meal's row: its foods, named by the meal for other apps ("Usual breakfast · 512 kcal").
    init(entries: [LogEntry], text: String) {
        id = entries.first?.uuid ?? UUID()
        more = entries.dropFirst().map(\.uuid)
        self.text = text
    }

    /// Every entry it carries.
    var ids: [UUID] { [id] + (more ?? []) }

    /// The bundle identifier plus ".diary-entry", as the Info.plists declare it (identifiers live in
    /// Config/Base.xcconfig only; an app always has a bundle identifier).
    static let typeIdentifier = (Bundle.main.bundleIdentifier ?? AppInfo.name.lowercased()) + ".diary-entry"

    static var transferRepresentation: some TransferRepresentation {
        // The id stays inside Nina (other apps don't see this representation at all).
        CodableRepresentation(for: NinaEntryDrag.self, contentType: .ninaDiaryEntry)
            .visibility(.ownProcess)
        ProxyRepresentation(exporting: { (drag: NinaEntryDrag) -> String in drag.text })
    }

    /// Option held as the entries are dropped (Mac): copy them instead of moving them.
    @MainActor
    static var copiesOnDrop: Bool {
        #if os(macOS)
        NSEvent.modifierFlags.contains(.option)
        #else
        false
        #endif
    }
}

extension AppModel {
    /// The live entries behind dragged items, each once, in diary order.
    func todayDraggedEntries(_ drags: [NinaEntryDrag]) -> [LogEntry] {
        let ids = Array(Set(drags.flatMap(\.ids)))
        guard !ids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<LogEntry>(
            predicate: #Predicate<LogEntry> { ids.contains($0.uuid) && $0.deletedAt == nil },
            sortBy: [SortDescriptor(\.time), SortDescriptor(\.sortOrder)]
        )
        return (try? container.mainContext.fetch(descriptor)) ?? []
    }

    /// Entries dropped on a day (and a meal, when given): moved there like Move to Day… – same
    /// time of day, Undo in the toast. With Option held on the Mac they are copied instead, as ⌘V
    /// pastes them (planned on a day still ahead), also with Undo. False when nothing changes.
    @discardableResult
    func todayDrop(_ drags: [NinaEntryDrag], on day: DayKey, meal: String? = nil) -> Bool {
        let entries = todayDraggedEntries(drags)
        guard !entries.isEmpty else { return false }
        if NinaEntryDrag.copiesOnDrop {
            copy(entries, to: day, meal: meal, status: day > today ? .planned : .eaten)
            return true
        }
        guard entries.contains(where: { $0.dayKey != day || (meal != nil && $0.meal != meal) }) else { return false }
        todayMove(entries, to: day, meal: meal)
        return true
    }
}
