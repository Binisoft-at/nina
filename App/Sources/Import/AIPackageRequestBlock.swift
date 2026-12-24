import SwiftUI
import BinisoftKit
import NinaCore

/// Step 1's request (round 8): "What should the AI do?" – the words, quick picks ("Plan the next 3
/// days") and the days it is about: one to 14, from a month back ("log what I ate") to a month
/// ahead. A quick pick keeps its days relative to today; days set here stay on their dates. Kept
/// on this device with the photos (`AIPackageStore.request`); the package then carries these days
/// – their goals, entries and water – and the README asks the AI for diary rows that only add.
struct AIPackageRequestBlock: View {
    let store: AIPackageStore
    let today: DayKey
    /// Clear: the words and days go (with Undo, in the view that has the toasts).
    let onClear: () -> Void

    @FocusState private var focused: Bool

    private var request: AIPackageRequest { store.request }
    private var range: AIPackageRequest.DayRange { request.range(today: today) }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("What should the AI do?")
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
                    .info(AIPackageText.requestTitle, AIPackageText.requestInfo)
                Spacer(minLength: NinaSpace.s)
                if request != AIPackageRequest() {
                    Button("Clear", systemImage: "xmark.circle.fill", action: clear)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Clear the Request")
                }
            }
            field
            NinaFlow {
                ForEach(AIPackageRequest.Pick.allCases) { pick in
                    FilterChip(pick.chip, symbol: pick.symbol, isOn: request.pick == pick) {
                        store.choose(pick)
                    }
                    .accessibilityLabel(pick.title)
                }
            }
            .sensoryFeedback(NinaHaptic.selection, trigger: request.pick)
            days
        }
    }

    /// The words, a few lines high; Return makes a new line (the request can be a list). Scrolling
    /// the page puts the keyboard away.
    private var field: some View {
        TextField(AIPackageText.requestPlaceholder, text: textBinding, axis: .vertical)
            .textFieldStyle(.plain)
            .lineLimit(2...6)
            .font(NinaFont.row)
            .focused($focused)
            .padding(NinaSpace.m)
            .background(NinaColor.card, in: RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous)
                    .strokeBorder(focused ? NinaColor.accent : Color.secondary.opacity(0.35), lineWidth: focused ? 1.5 : 1)
            }
            .accessibilityLabel("What should the AI do?")
    }

    /// "Thu, Jan 10 – Sat, Jan 12" (in the system's date order, as the From picker under it), the
    /// first day and how many days.
    private var days: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Label {
                Text(AIPackageDates.range(range, today: today))
                    .font(NinaFont.row)
                    .monospacedDigit()
            } icon: {
                Image(systemName: "calendar")
                    .foregroundStyle(NinaColor.accent)
            }
            .accessibilityLabel("Days: \(AIPackageDates.range(range, today: today)), \(AIPackageRequest.daysText(range.days))")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.l) {
                    startPicker
                    dayStepper
                }
                VStack(alignment: .leading, spacing: NinaSpace.s) {
                    startPicker
                    dayStepper
                }
            }
            Text(AIPackageText.requestFooter)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var startPicker: some View {
        DatePicker("From", selection: startBinding, in: earliest...latest, displayedComponents: .date)
            .fixedSize()
    }

    private var dayStepper: some View {
        Stepper(value: daysBinding, in: 1...AIPackageRequest.maxDays) {
            Text(AIPackageRequest.daysText(range.days))
                .monospacedDigit()
        }
        .fixedSize()
        .accessibilityValue(AIPackageRequest.daysText(range.days))
    }

    private var earliest: Date { today.adding(days: -AIPackageRequest.daysBack).date() }
    private var latest: Date { today.adding(days: AIPackageRequest.daysAhead).date() }

    private var textBinding: Binding<String> {
        Binding(get: { store.request.text }, set: { store.setRequestText($0) })
    }

    /// Another first day: the days stay on these dates (no quick pick any more).
    private var startBinding: Binding<Date> {
        Binding(get: { range.start.date() }, set: { date in
            store.setRange(start: DayKey(date: date), days: range.days, today: today)
        })
    }

    private var daysBinding: Binding<Int> {
        Binding(get: { range.days }, set: { count in
            store.setRange(start: range.start, days: count, today: today)
        })
    }

    private func clear() {
        focused = false
        onClear()
    }
}

/// The request's days as the app shows dates: in the system's order ("Fri, Dec 25 – Sun, Dec 27"
/// in the US, "Fri 25 Dec – Sun 27 Dec" in Austria), like the From picker and Today. NinaCore's
/// `AIPackageRequest.rangeText` stays for the message to the AI (plain English, day first).
enum AIPackageDates {
    /// "Fri, Dec 25 – Sun, Dec 27"; one day as `day`; with the years when a day isn't this year.
    static func range(_ range: AIPackageRequest.DayRange, today: DayKey, calendar: Calendar = .current) -> String {
        if range.days == 1 { return day(range.start, today: today, calendar: calendar) }
        let withYears = range.start.year != range.end.year || range.start.year != today.year
        return dateText(range.start, withYear: withYears, calendar: calendar) + " – "
            + dateText(range.end, withYear: withYears, calendar: calendar)
    }

    /// "Today · Thu, Dec 24", "Yesterday · Wed, Dec 23", "Tomorrow · Fri, Dec 25", "Sat, Dec 26".
    static func day(_ day: DayKey, today: DayKey, calendar: Calendar = .current) -> String {
        let text = dateText(day, withYear: day.year != today.year, calendar: calendar)
        switch today.days(to: day, calendar: calendar) {
        case 0: return "Today · " + text
        case 1: return "Tomorrow · " + text
        case -1: return "Yesterday · " + text
        default: return text
        }
    }

    private static func dateText(_ day: DayKey, withYear: Bool, calendar: Calendar) -> String {
        let date = day.date(calendar: calendar)
        if withYear {
            return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
        }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
