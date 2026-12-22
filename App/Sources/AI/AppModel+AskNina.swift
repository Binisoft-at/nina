import Foundation
import BinisoftKit
import NinaCore

extension AppModel {
    /// Opens Ask Nina – iPhone and iPad as a sheet, the Mac as its sidebar page – with `text`
    /// ready in the question field (`nina://ask?text=…`, "Ask Nina about this day"). The person
    /// sends it; nothing goes out on its own.
    ///
    /// - Parameter newChat: start a fresh chat for the text (a question about something else than
    ///   the chat on screen).
    func askNina(_ text: String? = nil, newChat: Bool = false) {
        let ask = AskNina.current(self)
        ask.loadIfNeeded(today: today)
        let prepared = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !prepared.isEmpty, !ask.isRunning {
            if newChat, !ask.chat.isEmpty { ask.newChat() }
            ask.draft = prepared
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
