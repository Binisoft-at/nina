import Foundation
import Observation
import BinisoftKit
import NinaCore

// The evening summary written by Ask Nina (Settings → AI → "Evening summary with AI", off by
// default; NinaCore `AIDayNote`): 3–5 sentences on the "Your day" card – on plan or not, what it
// means for the plan and for general health, one tip.
//
// - When: today's note is written on its own once, after 19:00, the first time the card shows
//   with enough logged (one request, medium depth, no tools). After that only a tap writes it
//   again: "Update" when the day's data changed since, "Try Again" after a failed try.
// - What goes out: the day's facts as text (`AIDayNote.request`) – Apple Health values only while
//   "Share Apple Health values" is on. Nothing without a key, consent and "Use AI in Nina".
// - Where it stays: a device-only file next to the chats (Application Support/Nina/Device only/
//   Ask Nina/day-notes.json, never iCloud or backups); Delete Chat History removes it too.
// - The demo never sends: `-DemoScreen daysummary:ai` shows a made-up note (`AIDayNote.demoText`).

@MainActor
@Observable
final class AIDayNotes {
    /// This device's notes.
    static let live = AIDayNotes(demo: false)
    /// The demo and the tour's practice page: never sends, keeps nothing.
    static let demo = AIDayNotes(demo: true)

    static func current(_ app: AppModel) -> AIDayNotes {
        app.launch.isDemo || app.isSandbox ? demo : live
    }

    let isDemo: Bool
    /// The demo shows its made-up note (`-DemoScreen daysummary:ai`).
    var showsDemoNote = false
    private(set) var notes: [DayKey: AIDayNote] = [:]
    /// Days whose note is being written.
    private(set) var writing: Set<DayKey> = []
    /// Why the last try for a day failed (the error's title).
    private(set) var problems: [DayKey: String] = [:]

    /// Days tried since the app started: a failed automatic try isn't repeated on its own.
    @ObservationIgnored private var tried: Set<DayKey> = []
    @ObservationIgnored private var tasks: [DayKey: (task: Task<Void, Never>, conversation: AIConversation)] = [:]
    @ObservationIgnored private let file = DeviceOnlyFile<[AIDayNote]>(name: AskNinaFiles.folderName + "/day-notes.json")

    init(demo: Bool) {
        isDemo = demo
        guard !demo else { return }
        for note in file.read() ?? [] { notes[note.day] = note }
    }

    // MARK: State

    /// "Use AI in Nina" and "Evening summary with AI" are on (all devices); the demo only on its
    /// screen.
    func isOn(_ app: AppModel) -> Bool {
        if isDemo { return showsDemoNote && app.launch.isDemo }
        return AskNina.isOn(app) && app.settings.synced.aiEveningSummary
    }

    /// Key, consent and model are there: a note can be written.
    func canWrite(_ app: AppModel) -> Bool {
        !isDemo && isOn(app) && AskNina.live.canSend
    }

    /// What the card and the detail show for `day`; `fingerprint` of the day's facts now (nil
    /// while they load).
    func display(app: AppModel, day: DayKey, fingerprint: String?) -> AIDayNote.Display {
        AIDayNote.display(isOn: isOn(app), note: notes[day], fingerprint: fingerprint, isWriting: writing.contains(day),
                          problem: problems[day])
    }

    // MARK: Writing

    /// The card has the day's facts: the demo puts its note in; today's note is written on its
    /// own when it is due (after 19:00, once).
    func dayLoaded(app: AppModel, facts: AIDayNote.Facts, fingerprint: String) {
        let day = facts.day
        if isDemo {
            guard showsDemoNote, notes[day]?.fingerprint != fingerprint else { return }
            notes[day] = AIDayNote(day: day, fingerprint: fingerprint, text: AIDayNote.demoText(facts.summary))
            return
        }
        guard canWrite(app) else { return }
        let start = app.settings.dayStartHour
        let now = ClockTime.diaryMinutes(ClockTime.minutes(of: Date()), dayStartHour: start)
        guard AIDayNote.isDue(day: day, today: app.today, nowMinutes: now, verdict: facts.summary.verdict,
                              hasNote: notes[day] != nil, triedToday: tried.contains(day)) else { return }
        write(app: app, facts: facts, fingerprint: fingerprint)
    }

    /// Writes the day's note: one request, medium depth, no tools. "Update" and "Try Again" call
    /// this; the note in place stays until the new one is there.
    func write(app: AppModel, facts: AIDayNote.Facts, fingerprint: String) {
        let day = facts.day
        guard canWrite(app), !writing.contains(day) else { return }
        let service = AskNina.live.service
        tried.insert(day)
        problems[day] = nil
        let conversation: AIConversation
        var settings: AIConversationSettings
        do {
            settings = try service.conversationSettings(system: AIDayNote.system)
            conversation = try service.makeConversation(system: AIDayNote.system)
        } catch {
            problems[day] = (error as? AIError ?? .noModel).title
            return
        }
        settings.effort = AIDayNote.effort
        settings.maxTokens = AIDayNote.maxTokens
        let chosen = settings.adapted(to: service.selectedModel)
        let request = AIDayNote.request(facts, today: app.today, calendar: app.store.calendar)
        let today = app.today
        writing.insert(day)
        AppLog.notice("Ask Nina: writing the evening summary of \(day.rawValue)", category: "ai")
        let task = Task { [weak self] in
            await conversation.update(from: chosen)
            var answer = ""
            var ending = AITurnEnding.cancelled
            for await event in conversation.send(request) {
                switch event {
                case .messageAdded(let message) where message.role == .assistant:
                    answer += message.text
                case .finished(let result):
                    ending = result.ending
                default:
                    break
                }
            }
            self?.finish(day: day, fingerprint: fingerprint, answer: answer, ending: ending, today: today)
        }
        tasks[day] = (task: task, conversation: conversation)
    }

    private func finish(day: DayKey, fingerprint: String, answer: String, ending: AITurnEnding, today: DayKey) {
        // Deleted meanwhile (Delete Chat History): nothing to keep.
        guard tasks.removeValue(forKey: day) != nil else { return }
        writing.remove(day)
        let text = AIDayNote.cleaned(answer)
        if ending == .completed || ending == .cutOff, !text.isEmpty {
            notes[day] = AIDayNote(day: day, fingerprint: fingerprint, text: text)
            problems[day] = nil
            file.write(AIDayNote.kept(Array(notes.values), today: today))
            return
        }
        if case .failed(let error) = ending { AskNina.live.service.handle(error) }
        switch ending {
        case .cancelled:
            problems[day] = nil
        case .completed, .cutOff:
            problems[day] = "No summary came back"
        default:
            problems[day] = ending.error?.title ?? "No summary came back"
        }
        AppLog.notice("Ask Nina: no evening summary (\(problems[day] ?? "stopped"))", category: "ai")
    }

    // MARK: Deleting

    /// Settings → AI → Delete Chat History (the file goes with the chats' folder).
    func deleteAll() {
        guard !isDemo else { return }
        for running in tasks.values {
            running.task.cancel()
            let conversation = running.conversation
            Task { await conversation.cancel() }
        }
        tasks = [:]
        writing = []
        problems = [:]
        notes = [:]
        file.write(nil)
    }
}
