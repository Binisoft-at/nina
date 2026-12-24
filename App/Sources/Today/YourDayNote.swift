import SwiftUI
import BinisoftKit
import NinaCore

// The "Your day" card's and detail's parts for Ask Nina (round 8): the note it wrote in the
// evening (`AIDayNotes`, NinaCore `AIDayNote`) as "Nina's take" (on the card with Nina beside it
// while the buddy is shown), what's happening with it ("Nina is writing your summary…", "Your day
// changed since – Update", "Try Again") and the button "Ask Nina about this day", which opens the
// chat with a prepared question (sent only when the person taps Send).

/// The day as the card and the detail have it: the summary, and – with the evening summary on –
/// the facts Ask Nina writes from and their fingerprint.
struct YourDayLoaded {
    var summary: DaySummary.Summary
    var facts: AIDayNote.Facts?
    var fingerprint: String?
}

extension DaySummaryData {
    /// The card's and the detail's load: the summary; with the evening summary on also its facts
    /// (Apple Health values in them only while "Share Apple Health values" is on).
    static func loadForView(app: AppModel, day: DayKey) async -> YourDayLoaded {
        guard AIDayNotes.current(app).isOn(app) else {
            return YourDayLoaded(summary: await load(app: app, day: day))
        }
        let loaded = await loadWithFacts(app: app, day: day, includeHealth: AskNina.current(app).sharesHealth)
        return YourDayLoaded(summary: loaded.summary, facts: loaded.facts,
                             fingerprint: AIDayNote.fingerprint(loaded.facts, calendar: app.store.calendar))
    }

    /// `key` and the evening summary's switch.
    static func viewKey(_ app: AppModel, day: DayKey) -> String {
        key(app, day: day) + "-\(AIDayNotes.current(app).isOn(app))"
    }
}

/// The note Ask Nina wrote, labelled "Nina's take" – on Today's card with Nina beside it (a
/// decorative 32 pt circle) while the buddy is shown, left out at the accessibility text sizes.
struct YourDayNoteText: View {
    let note: AIDayNote
    /// Buddy presence compact or full, on the card (the detail keeps the label only).
    var showsBuddy = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let withBuddy = showsBuddy && !typeSize.isAccessibilitySize
        HStack(alignment: .top, spacing: NinaSpace.m) {
            if withBuddy {
                NinaBuddyAvatar(size: 32, state: .explaining, shape: .circle)
            }
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                label(withBuddy: withBuddy)
                    .font(NinaFont.label)
                    // Not `.secondary` (4.00 : 1 on a white card): readable at 4.5 : 1.
                    .foregroundStyle(NinaColor.neutralInk)
                Text(note.text)
                    .font(NinaFont.rowDetail)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    /// "Nina's take": with ✦ when Nina herself isn't beside it – right before the words, so the
    /// note under it lines up with the ✦.
    @ViewBuilder
    private func label(withBuddy: Bool) -> some View {
        if withBuddy {
            Text(YourDayText.ninasTake)
        } else {
            Label(YourDayText.ninasTake, systemImage: "sparkles")
                .labelStyle(YourDayLabelStyle(spacing: NinaSpace.xs))
        }
    }
}

/// A Label with its icon right before its words, on the first line ("✦ Ask Nina about this day",
/// "Nina's take", "Nina noticed a new pattern"). Inside a List row a plain Label gets the row's
/// wide icon column, which leaves the icon about 20 pt from its words.
struct YourDayLabelStyle: LabelStyle {
    /// Icon → words: `s` for a link, `xs` for a small caption.
    var spacing: CGFloat = NinaSpace.s

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing) {
            configuration.icon
            configuration.title
        }
    }
}

/// What's happening with the note: being written, out of date ("Update"), failed ("Try Again").
/// Update and Try Again only show when a note can be written (key, consent, model).
struct YourDayNoteStatus: View {
    let day: DayKey
    let loaded: YourDayLoaded
    let display: AIDayNote.Display

    @Environment(AppModel.self) private var app

    var body: some View {
        if display.isWriting {
            HStack(spacing: NinaSpace.s) {
                ProgressView()
                    .controlSize(.small)
                Text(display.note == nil ? "Nina is writing your summary…" : "Nina is updating your summary…")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } else if display.offersUpdate, canWrite {
            line("Your day changed since this was written.", button: "Update")
        } else if display.offersRetry, canWrite, let problem = display.problem {
            line("No summary from Ask Nina: \(problem).", button: "Try Again")
        }
    }

    private var canWrite: Bool {
        loaded.facts != nil && AIDayNotes.current(app).canWrite(app)
    }

    private func line(_ text: String, button: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
            Text(text)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(button) { write() }
                .ninaLink()
                .font(NinaFont.note.weight(.semibold))
        }
    }

    private func write() {
        guard let facts = loaded.facts, let fingerprint = loaded.fingerprint else { return }
        AIDayNotes.current(app).write(app: app, facts: facts, fingerprint: fingerprint)
    }
}

/// "Ask Nina about this day": a new chat with the question ready.
struct YourDayAskButton: View {
    let day: DayKey

    @Environment(AppModel.self) private var app

    var body: some View {
        Button {
            app.askNina(AIAssistant.dayQuestion(day, today: app.today, calendar: app.store.calendar), newChat: true)
        } label: {
            Label(YourDayText.askNina, systemImage: "sparkles")
        }
        .ninaLink()
        .accessibilityHint("Opens Ask Nina with a question about \(YourDayText.spokenDay(day, today: app.today)), ready to send")
    }
}

/// The detail's Ask Nina section: the note (or a button to write one, with the evening summary
/// on) and "Ask Nina about this day".
struct YourDayNoteSection: View {
    let day: DayKey
    let loaded: YourDayLoaded

    @Environment(AppModel.self) private var app

    var body: some View {
        let notes = AIDayNotes.current(app)
        let display = notes.display(app: app, day: day, fingerprint: loaded.fingerprint)
        Section {
            if let note = display.note {
                YourDayNoteText(note: note)
                    .padding(.vertical, NinaSpace.xxs)
            }
            if display.note != nil || display.isWriting || display.problem != nil {
                YourDayNoteStatus(day: day, loaded: loaded, display: display)
            } else if notes.isOn(app), notes.canWrite(app), let facts = loaded.facts, let fingerprint = loaded.fingerprint,
                      loaded.summary.verdict != .notEnoughLogged {
                Button {
                    notes.write(app: app, facts: facts, fingerprint: fingerprint)
                } label: {
                    Label("Write a Summary with Ask Nina", systemImage: "text.quote")
                }
                .ninaLink()
            }
            YourDayAskButton(day: day)
            #if os(macOS)
            // The Mac's list cuts a section footer to one line: the notice is a row there.
            if notes.isOn(app) {
                Text(YourDayText.noteFooter)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            #endif
        } header: {
            Text("Ask Nina")
        } footer: {
            #if !os(macOS)
            if notes.isOn(app) {
                Text(YourDayText.noteFooter)
            }
            #endif
        }
        .ninaRowSurface()
    }
}

extension YourDayText {
    static let noteFooter = "Ask Nina writes the evening summary once, after 7 pm, from this day's numbers and your markers. "
        + "It's kept on this device only. AI can be wrong – the numbers on this page are Nina's own."
}
