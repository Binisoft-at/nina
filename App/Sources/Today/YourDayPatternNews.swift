import SwiftUI
import Observation
import NinaCore

// Nina tells you when a new pattern shows up (round 8, NinaCore `PatternNews`): today's and
// yesterday's "Your day" card end with one row – "Nina noticed a new pattern" (with Nina beside it
// unless the card already shows her), the strongest pattern you haven't been told about, its title
// and finding. A tap opens it on the Patterns page (`AppSheet.patterns`), ✕ puts it away; either
// way it is told. It is a hint Nina offers on her own, so with the buddy quiet (`BuddyPresence`)
// the row isn't there at all – the Patterns page still lists everything and tells about all it
// shows. What was told stays on this device (UserDefaults "nina.patterns.told", never iCloud); a
// pattern that goes away and comes back – or turns from good news into worth a look – is news again.

/// What this device has told the person about (`PatternNews` keys).
@MainActor
@Observable
final class PatternNewsMemory {
    /// This device's, kept in UserDefaults.
    static let live = PatternNewsMemory(demo: false)
    /// The demo and the tour's practice page: starts empty, keeps nothing.
    static let demo = PatternNewsMemory(demo: true)

    static func current(_ app: AppModel) -> PatternNewsMemory {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    let isDemo: Bool
    private(set) var told: Set<String> = []
    /// The day one was last opened or put away (`DayKey.rawValue`): one new pattern an evening,
    /// the next one tomorrow – never several in a row.
    private(set) var toldDay = ""

    /// Where `toldDay` is kept (this device).
    static let toldDayKey = PatternNews.storageKey + ".day"

    init(demo: Bool) {
        isDemo = demo
        guard !demo else { return }
        told = PatternNews.decoded(UserDefaults.standard.string(forKey: PatternNews.storageKey) ?? "")
        toldDay = UserDefaults.standard.string(forKey: Self.toldDayKey) ?? ""
    }

    /// The pattern to tell about now, if any: none on a day one was already told.
    func news(_ result: NutritionPatterns.Result, today: DayKey) -> NutritionPatterns.Pattern? {
        guard toldDay != today.rawValue else { return nil }
        return PatternNews.news(result: result, told: told)
    }

    /// Forgets the patterns that are gone (nothing with too few days to look).
    func remember(_ result: NutritionPatterns.Result) {
        keep(PatternNews.remembered(told: told, result: result))
    }

    /// Opened, or put away with ✕ (on `today`: the next one waits for tomorrow).
    func tell(_ pattern: NutritionPatterns.Pattern, today: DayKey) {
        keep(PatternNews.telling(pattern, told: told))
        toldDay = today.rawValue
        guard !isDemo else { return }
        UserDefaults.standard.set(toldDay, forKey: Self.toldDayKey)
    }

    /// The Patterns page showed `result`: all of it is told.
    func seen(_ result: NutritionPatterns.Result) {
        keep(PatternNews.seen(result, told: told))
    }

    private func keep(_ next: Set<String>) {
        guard next != told else { return }
        told = next
        guard !isDemo else { return }
        UserDefaults.standard.set(PatternNews.encoded(next), forKey: PatternNews.storageKey)
    }
}

extension YourDayCard {
    /// Today's card and yesterday's tell about new patterns (the patterns end yesterday); never
    /// the tour's practice page, and not with the buddy quiet (a hint nobody asked for).
    @MainActor
    static func tellsPatterns(app: AppModel, day: DayKey) -> Bool {
        !app.isSandbox && (day == app.today || day == app.today.adding(days: -1))
            && BuddyPresence.current(app).showsProactiveHints
    }

    /// The patterns' `.task(id:)`: reloads with the diary, the day and Health's weights, like
    /// the card's own load; "off" on other days.
    @MainActor
    static func patternsKey(app: AppModel, day: DayKey) -> String {
        tellsPatterns(app: app, day: day) ? NutritionInsights.key(app) : "off-\(day.rawValue)"
    }
}

/// "Nina noticed a new pattern" under the Your day card's content: the pattern's title and finding
/// (a tap opens it with its numbers) and ✕ – with Nina leading (a decorative 28 pt circle) when
/// the card has no other Nina, left out at the accessibility text sizes.
struct YourDayPatternNewsRow: View {
    let pattern: NutritionPatterns.Pattern
    /// Nina beside the row (buddy presence compact or full, and the card shows no other Nina).
    var showsBuddy = false

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: openPattern) {
            HStack(alignment: .top, spacing: NinaSpace.s) {
                if showsBuddy, !typeSize.isAccessibilitySize {
                    NinaBuddyAvatar(size: 28, state: .explaining, shape: .circle)
                }
                text
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .ninaPressable(.tile, plainOnMac: true)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens the pattern with the numbers behind it")
        // ✕ over the top corner, not a column of its own: the finding below it gets the panel's
        // whole width (the caption and the title keep clear of it).
        .overlay(alignment: .topTrailing) {
            Button(action: putAway) {
                Image(systemName: "xmark")
                    .font(NinaFont.micro)
                    .foregroundStyle(.secondary)
                    .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                    .contentShape(.rect)
            }
            .ninaPressable(plainOnMac: true)
            .padding(.top, -NinaSpace.s)
            .padding(.trailing, -NinaSpace.s)
            .accessibilityLabel("Dismiss")
            .accessibilityHint("Hides it here. It stays on the Patterns page.")
        }
        .ninaInner()
    }

    /// The room the ✕ takes at the top right (its 44 pt target, 8 pt of it in the panel's padding).
    private static let closeRoom = NinaSpace.hitTarget - NinaSpace.s

    private var text: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            // The icon right before the words, lined up with the title (not a list row's icon column).
            Label {
                Text(PatternNewsText.caption)
                    .foregroundStyle(pattern.tone.ink)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(pattern.tone.fill)
            }
            .labelStyle(YourDayLabelStyle(spacing: NinaSpace.xs))
            .font(NinaFont.micro)
            .padding(.trailing, Self.closeRoom)
            Text(pattern.title)
                .font(NinaFont.row.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.trailing, Self.closeRoom)
            Text(pattern.finding)
                .font(NinaFont.note)
                // Not `.secondary`: 3.87 : 1 on the light inner panel – this keeps 4.5 : 1.
                .foregroundStyle(NinaColor.neutralInk)
                // One or two lines; with the largest text sizes more, so it still says something.
                .lineLimit(typeSize.isAccessibilitySize ? 5 : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Good news: a thumbs-up in the accent; worth a look: an attention mark in the warm tone.
    private var symbol: String {
        pattern.isPositive ? "hand.thumbsup.fill" : "exclamationmark.circle.fill"
    }

    private var spoken: String {
        let group = pattern.isPositive ? PatternsText.good : PatternsText.worthALook
        return "\(PatternNewsText.caption), \(group.lowercased()): \(pattern.title). \(pattern.finding)"
    }

    private func openPattern() {
        PatternNewsMemory.current(app).tell(pattern, today: app.today)
        app.present(.patterns(pattern.id))
    }

    private func putAway() {
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) {
            PatternNewsMemory.current(app).tell(pattern, today: app.today)
        }
    }
}

enum PatternNewsText {
    /// The row's caption: Nina tells it (the buddy isn't quiet whenever the row shows).
    static let caption = "Nina noticed a new pattern"
}
