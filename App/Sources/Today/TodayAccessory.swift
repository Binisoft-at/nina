import SwiftUI
import SwiftData
import BinisoftKit
import NinaCore
#if os(iOS)
import UIKit
#endif

#if os(iOS)
/// The Liquid Glass bar above the tab bar (round 9, "Tell Nina what you ate"). It is the way in to
/// Log Food and names where the food goes: "✎ Yesterday's Breakfast – what did you eat?" plus 💧.
/// It never folds into the tab bar (`tabBarMinimizeBehavior(.never)`, RootView) and nothing
/// changes while Today scrolls. It shows something else only
/// - for a toast with Undo, right after something changed (it *is* the toast on iPhone – one
///   floating layer instead of a toast over the bar, `AppChrome.accessoryShowsToasts`);
/// - while Nina logs what was typed (`QuickLog`): "✦ Nina is logging for yesterday's Dinner…" with
///   Stop;
/// - once Nina is done and its day isn't on Today's screen: "✦ Nina added 2 foods to yesterday's
///   Dinner · Show" until it is tapped or 2 minutes pass.
///
/// The system draws the accessory twice (expanded and inline), so everything that matters lives in
/// the model (`AppModel.logBarTarget`, `QuickLog`); the view's own state only plays haptics.
struct TodayAccessory: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Bumps the drop's bounce.
    @State private var waterTaps = 0
    /// Plays the soft Undo haptic.
    @State private var undoTaps = 0
    /// Round 10: above Today's log field (`TodayLogBar`) – only the toast and Nina's states, in a
    /// glass capsule of its own while there is one; nothing in place of the entry.
    let statusOnly: Bool

    init(statusOnly: Bool = false) {
        self.statusOnly = statusOnly
    }

    /// What the bar shows now (first match wins).
    private enum Mode: Equatable {
        case toast(UUID)
        case working(UUID)
        case finished(UUID)
        case entry
    }

    /// The toast, while the bar is the toast host (iPhone, no sheet, not the search tab).
    private var toast: Toast? {
        AppChrome.accessoryShowsToasts(app) ? app.toasts.current : nil
    }

    private var quickLog: QuickLog { QuickLog.current(app) }

    /// A finished Nina job the bar offers to show: not seen yet, and its day isn't the one Today
    /// shows right now (there the meal's own row has the report). Round 10: a suggestion that waits
    /// for Add (package A's review) shows on Today too – it needs a tap, a report doesn't.
    private var finishedJob: QuickLogJob? {
        guard let job = quickLog.unseen else { return nil }
        if !job.isReview, app.tab == .today, app.selectedDay == job.request.target.day { return nil }
        return job
    }

    private var mode: Mode {
        if let toast { return .toast(toast.id) }
        if let job = quickLog.running { return .working(job.id) }
        if let job = finishedJob { return .finished(job.id) }
        return .entry
    }

    var body: some View {
        content
            .padding(.leading, NinaSpace.l)
            .padding(.trailing, NinaSpace.xs + 2)
            .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: mode)
            // The bar has a fixed height: larger text would be cut off.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .sensoryFeedback(NinaHaptic.success, trigger: toast?.id) { _, new in new != nil }
            .sensoryFeedback(NinaHaptic.undo, trigger: undoTaps)
            .onChange(of: toast?.id) { _, new in
                if new != nil { announce() }
            }
            .task(id: quickLog.unseen?.id) {
                await expireFinished()
            }
            .modifier(TodayAccessoryStatusChrome(isOn: statusOnly, shows: mode != .entry))
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .toast:
            if let toast {
                toastView(toast)
                    .transition(.blurReplace)
            }
        case .working:
            if let job = quickLog.running {
                workingView(job)
                    .transition(.blurReplace)
            }
        case .finished:
            if let job = finishedJob {
                finishedView(job)
                    .transition(.blurReplace)
            }
        case .entry:
            if statusOnly {
                // Nothing to say: no height – but a view stays, so the toast's haptic and its
                // VoiceOver line still come (a view that only appears with the toast never sees it
                // change).
                Color.clear
                    .frame(height: 0)
                    .accessibilityHidden(true)
            } else {
                entryView
                    .transition(.blurReplace)
            }
        }
    }

    // MARK: Entry

    /// "✎ Yesterday's Breakfast – what did you eat?" and 💧. When the question doesn't fit (the
    /// longer days and meals, a smaller iPhone, larger text) "Log yesterday's Breakfast…", then
    /// "Yesterday's Breakfast…", and only then "Yesterday · Breakfast". One tap opens Log Food with the field ready (`AppModel.openComposer`).
    private var entryView: some View {
        let target = app.logBarTarget
        let meals = app.settings.meals
        let ahead = target.day > app.today
        return HStack(spacing: NinaSpace.xs) {
            Button {
                app.openComposer(app.logBarEntry)
            } label: {
                HStack(spacing: NinaSpace.s) {
                    Image(systemName: "square.and.pencil")
                        .font(.body.weight(.medium))
                        .foregroundStyle(NinaColor.accent)
                        .accessibilityHidden(true)
                    if placement == .inline {
                        Text("Log")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            promptText(target.barPrompt(today: app.today, meals: meals))
                            promptText(target.barMedium(today: app.today, meals: meals))
                            promptText(target.barCompact(today: app.today, meals: meals))
                            promptText(target.barShort(today: app.today, meals: meals))
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log food")
            .accessibilityHint(hint(for: target))
            // A glass of water to the bar's day; none on a day ahead (water isn't planned).
            if !ahead, placement != .inline {
                waterButton(day: target.day)
            }
        }
    }

    private func promptText(_ text: String) -> some View {
        Text(text)
            .font(NinaFont.rowDetail.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    /// "To yesterday's Breakfast", "For tomorrow's Dinner".
    private func hint(for target: LogTarget) -> String {
        let word = app.defaultStatus(on: target.day) == .planned ? "For" : "To"
        return "\(word) \(app.mealPhrase(target.day, target.meal))"
    }

    private func waterButton(day: DayKey) -> some View {
        Button {
            waterTaps += 1
            app.addWater(app.settings.waterGlass, day: day)
        } label: {
            Image(systemName: "drop.fill")
                .foregroundStyle(NinaColor.water)
                .symbolEffect(.bounce, value: waterTaps)
                .symbolEffectsRemoved(reduceMotion)
                .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                .contentShape(.rect)
        }
        .ninaPressable(plainOnMac: true)
        .accessibilityLabel("Add a glass of water")
    }

    // MARK: Toast

    /// "✓ Added Banana to Breakfast · 105 kcal   Undo" on one line (the middle gives way).
    private func toastView(_ toast: Toast) -> some View {
        HStack(spacing: NinaSpace.s) {
            Image(systemName: toast.symbol)
                .foregroundStyle(NinaColor.accent)
                .accessibilityHidden(true)
            // Shrinks a little before the middle gives way, so "Breakfast" stays whole.
            Text(toast.message)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            if toast.undo != nil {
                Button {
                    undoTaps += 1
                    app.toasts.performUndo()
                } label: {
                    // Air before the capsule's round end, as much as the ✓ has on the left.
                    Text("Undo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NinaColor.accent)
                        .padding(.horizontal, NinaSpace.s)
                        .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget, alignment: .trailing)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilitySortPriority(1)
            } else {
                Color.clear
                    .frame(width: 1, height: NinaSpace.hitTarget)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// VoiceOver hears the toast: "Added Banana to Breakfast · 105 kcal. Undo in the bar below."
    private func announce() {
        guard let toast else { return }
        let undo = toast.undo != nil ? " Undo in the bar below." : ""
        UIAccessibility.post(notification: .announcement, argument: toast.message + "." + undo)
    }

    // MARK: Nina

    /// "✦ Nina is logging for yesterday's Dinner…" and Stop; "Still working on …" after 12 s. Where
    /// that doesn't fit (larger text), a shorter wording whole – "Logging for yesterday's Dinner…",
    /// then "Nina is logging…" – never a line cut in the middle.
    private func workingView(_ job: QuickLogJob) -> some View {
        let phrase = app.mealPhrase(job.request.target.day, job.request.target.meal)
        let slow = isSlow(job)
        let text = slow ? "Still working on \(phrase)…" : "Nina is logging for \(phrase)…"
        let shorter = slow ? "Still working…" : "Logging for \(phrase)…"
        let shortest = slow ? "Still working…" : "Nina is logging…"
        return HStack(spacing: NinaSpace.s) {
            Image(systemName: "sparkles")
                .foregroundStyle(NinaColor.accent)
                .symbolEffect(.pulse, isActive: !reduceMotion)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                wholeLine(text)
                wholeLine(shorter)
                lastLine(shortest)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            Spacer(minLength: 0)
            Button {
                quickLog.stop(job.id)
            } label: {
                Text("Stop")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(NinaColor.accent)
                    .padding(.horizontal, NinaSpace.s) // as the toast's Undo
                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget, alignment: .trailing)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop Nina")
            .accessibilitySortPriority(1)
        }
        .accessibilityElement(children: .contain)
    }

    /// One of the bar's Nina lines, whole or not at all: `ViewThatFits` tries the next wording.
    private func wholeLine(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    /// The shortest wording: shrinks a little, then gives way at the end if even that doesn't fit.
    private func lastLine(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .truncationMode(.tail)
    }

    private func isSlow(_ job: QuickLogJob) -> Bool {
        if case .working(_, let slow) = job.state { return slow }
        return false
    }

    /// "✦ Nina added 2 foods to yesterday's Dinner · Show" (Today on that day, at that meal) and ×;
    /// "✦ Nina added 2 foods · Show" where the whole line doesn't fit.
    private func finishedView(_ job: QuickLogJob) -> some View {
        let line = finishedLine(job)
        return HStack(spacing: 0) {
            Button {
                app.showQuickLogResult(day: job.request.target.day, meal: job.request.target.meal, job: job.id)
            } label: {
                HStack(spacing: NinaSpace.s) {
                    Image(systemName: line.symbol)
                        .foregroundStyle(line.failed ? NinaColor.outside : NinaColor.accent)
                        .accessibilityHidden(true)
                    ViewThatFits(in: .horizontal) {
                        wholeLine(line.text)
                        wholeLine(line.compact)
                        lastLine(line.compact)
                    }
                    Spacer(minLength: NinaSpace.xs)
                    Text(job.isReview ? "Review" : "Show")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NinaColor.accent)
                }
                .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.text)
            .accessibilityHint(job.isReview ? "Opens Nina\u{2019}s suggestion – nothing is added before you tap Add" : "Shows it on Today")
            .accessibilityAddTraits(.isButton)
            Button {
                quickLog.markSeen(job.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }

    /// The report's short line, or what went wrong with the meal it was for; `compact` is the same
    /// without the day and meal ("Nina added 2 foods"), for when the whole line doesn't fit.
    private func finishedLine(_ job: QuickLogJob) -> (symbol: String, text: String, compact: String, failed: Bool) {
        let target = job.request.target
        switch job.state {
        case .done(let report):
            // The short line ends with the report's destination ("… to yesterday's Dinner").
            let place = " " + app.destination(target.day, target.meal, job.request.status)
            let compact = report.short.hasSuffix(place) ? String(report.short.dropLast(place.count)) : report.short
            return ("sparkles", report.short, compact, false)
        case .failed(let problem):
            let phrase = app.mealPhrase(target.day, target.meal)
            return ("exclamationmark.triangle.fill", "\(problem.text) · \(phrase)", problem.text, true)
        case .review:
            // Round 10: "✦ Nina's suggestion for yesterday's Dinner · Review" (LogReviewSheet).
            let phrase = app.mealPhrase(target.day, target.meal)
            return ("sparkles", "Nina\u{2019}s suggestion for \(phrase)", "Nina\u{2019}s suggestion", false)
        default:
            return ("sparkles", "Nina is done · \(app.mealPhrase(target.day, target.meal))", "Nina is done", false)
        }
    }

    /// Nina's "Show" line goes after 2 minutes (as the ⋯ Undo does). Both copies of the bar may
    /// wait; marking it seen twice changes nothing.
    private func expireFinished() async {
        guard let id = quickLog.unseen?.id else { return }
        try? await Task.sleep(for: .seconds(RecentUndo.lifetime))
        guard !Task.isCancelled, quickLog.unseen?.id == id else { return }
        quickLog.markSeen(id)
    }
}
#endif

/// Today in a compact line under the Mac sidebar (while another section shows): the ring, what's
/// left and the first focus nutrient. A click shows Today.
struct TodaySummaryLine: View {
    let day: DayKey
    @Environment(AppModel.self) private var app
    @Query private var entries: [LogEntry]

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<LogEntry> { $0.day == key && $0.deletedAt == nil })
    }

    var body: some View {
        let eaten = NutrientValues.sum(entries.filter(\.isEaten).map(\.values))
        let targets = app.settings.targets(for: day)
        let remaining = targets.energy - eaten.energy
        let fraction = targets.energy > 0 ? eaten.energy / targets.energy : 0
        return Button {
            app.show(day: day)
        } label: {
            HStack(spacing: NinaSpace.m) {
                ProgressRing(progress: fraction, lineWidth: 4.5, gapColor: .clear)
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(TodayLeftText.text(remaining, emoji: app.settings.todayCoachEmoji(for: day)))
                        .font(NinaFont.metricXS)
                        .foregroundStyle(remaining >= 0 ? Color.primary : NinaColor.outsideInk)
                        .contentTransition(.numericText(value: remaining))
                        .lineLimit(1)
                    if let first = app.settings.focus.first {
                        Text("\(first.shortTitle) \(Fmt.number(eaten.value(first))) of \(Fmt.nutrient(targets.target(for: first), first))")
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Show Today")
        .accessibilityHint("Shows today")
    }
}

/// "🏋️ 1,240 kcal left" / "150 kcal over": what's left of the day's target (the plan's day-type
/// target with a plan), with the day type's emoji in front.
private enum TodayLeftText {
    static func text(_ remaining: Double, emoji: String?) -> String {
        let amount = remaining >= 0 ? "\(Fmt.energy(remaining)) left" : "\(Fmt.energy(-remaining)) over"
        guard let emoji else { return amount }
        return "\(emoji) \(amount)"
    }
}
