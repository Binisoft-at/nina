import Foundation
import BinisoftKit
import NinaCore

extension AppModel {
    /// Opens Ask Nina – iPhone and iPad as a sheet, the Mac as its sidebar page – with `text`
    /// ready in the question field (`nina://ask?text=…`, "Ask Nina about this day"). The person
    /// sends it; nothing goes out on its own.
    ///
    /// - Parameters:
    ///   - newChat: start a fresh chat for the text (a question about something else than the chat
    ///     on screen).
    ///   - note: context that goes with the question, unseen in the chat (`AskNina.attach(note:)`):
    ///     "Explain with Nina" sends the patterns this way.
    func askNina(_ text: String? = nil, newChat: Bool = false, note: String? = nil) {
        let ask = AskNina.current(self)
        ask.loadIfNeeded(today: today)
        let prepared = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !prepared.isEmpty, !ask.isRunning {
            // A fresh chat – also when an empty one still holds a note from an earlier tap.
            if newChat, !ask.chat.isEmpty || !ask.chat.pendingNotes.isEmpty { ask.newChat() }
            ask.draft = prepared
            if let note { ask.attach(note: note) }
            ask.focusRequest += 1
        }
        #if os(macOS)
        sheet = nil
        sidebar = .ask
        #else
        if case .aiChat? = sheet { return }
        present(.aiChat)
        #endif
    }

    /// Ask Nina is turned on ("Use AI in Nina", all devices).
    var asksNina: Bool { AskNina.isOn(self) }
}
