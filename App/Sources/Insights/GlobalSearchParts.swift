import SwiftUI
import BinisoftKit
import NinaCore

// Parts of Search (GlobalSearchView, round 7): the recent searches it shows before you type, the
// "Log …" row for a typed meal, a found food's menu, and the tint a diary entry opened from Search
// gets on its day.

/// The recent searches (this device only): `SearchHistory` in the device's settings.
enum SearchRecents {
    static let key = "nina.recentSearches"
}

/// Before typing: the last searches, newest first – a tap searches again, a swipe forgets one,
/// "Clear" forgets them all.
struct SearchRecentsSection: View {
    let searches: [String]
    let pick: (String) -> Void
    let remove: (String) -> Void
    let clear: () -> Void

    var body: some View {
        Section {
            ForEach(searches, id: \.self) { (search: String) in
                Button {
                    pick(search)
                } label: {
                    HStack(spacing: NinaSpace.m) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(search)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: NinaSpace.s)
                        Image(systemName: "arrow.up.backward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Searches again")
                .swipeActions {
                    Button("Remove", systemImage: "xmark", role: .destructive) { remove(search) }
                }
                .contextMenu {
                    Button("Remove from Recent Searches", systemImage: "xmark") { remove(search) }
                }
            }
        } header: {
            HStack {
                Text("Recent searches")
                Spacer()
                Button("Clear", action: clear)
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                    .foregroundStyle(NinaColor.accent)
                    .textCase(nil)
            }
        }
        .ninaRowSurface()
    }
}

/// A typed meal ("2 eggs and a toast") in Search: one row on top that opens the log sheet with the
/// text in it – quick add shows what it understood, and one tap logs it all.
struct SearchQuickLogRow: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: NinaSpace.m) {
                NinaIconTile("text.badge.plus", hue: .food, size: 36)
                VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                    Text("Log \u{201C}\(text)\u{201D}\u{2026}")
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(NinaColor.accent)
                        .lineLimit(2)
                    Text("Nina reads each food with its amount")
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, NinaSpace.xxs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Log Food with this text")
    }
}

/// A found food's menu in Search: log it to a meal of today, its details, the star.
struct SearchFoodMenu: View {
    let record: FoodRecord

    @Environment(AppModel.self) private var app

    var body: some View {
        Button("Log", systemImage: "plus") { app.logFromSearch(record) }
        Menu {
            ForEach(app.settings.meals) { (slot: MealSlot) in
                Button("\(slot.emoji) \(slot.name)") { app.logFromSearch(record, meal: slot.id) }
            }
        } label: {
            Label("Log to", systemImage: "fork.knife")
        }
        Button("Food Details", systemImage: "info.circle") { app.sheet = .food(record) }
        let isFavorite = record.isFavorite || app.library.record(record.ref)?.isFavorite == true
        Button(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "star.slash" : "star") {
            app.toggleFavorite(record)
        }
    }
}

/// A diary row opened from Search is tinted for a moment (`AppModel.highlightedEntry`, set by
/// `showEntry` and cleared after about two seconds).
///
/// For Today's rows (DayView): `.diaryHighlight(entry.uuid)` on each entry row, plus `.id(entry.uuid)`
/// and, in its `ScrollViewReader`, `.onChange(of: app.highlightedEntry) { if let id = $1 {
/// withAnimation { proxy.scrollTo(id, anchor: .center) } } }` – the list then shows the entry.
/// It sets the row's background itself (Nina's card, the tint over it: `ninaRowSurface(_:)`), so it
/// replaces the row's own `.ninaRowSurface()`; `MealSection` puts the card on each row, never on the
/// Section, so the two never meet.
struct DiaryHighlight: ViewModifier {
    let id: UUID

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isOn = app.highlightedEntry == id
        content
            .ninaRowSurface(isOn ? NinaColor.accent.opacity(0.14) : nil)
            .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: isOn)
    }
}

extension View {
    /// Tints the row while `AppModel.highlightedEntry` is `id` (an entry opened from Search).
    func diaryHighlight(_ id: UUID) -> some View {
        modifier(DiaryHighlight(id: id))
    }
}
