import Foundation

/// What quick add ("2 eggs, 1 Wurstsemmel, coffee") does with the lines it understood and those it
/// didn't: nothing is dropped without a word. The button says how many lines it adds, the footer
/// what Return does, the toast names what wasn't found, and those lines stay in the field (the
/// search field; on iPhone and iPad Log Food's field at the bottom) to search for or create.
public enum QuickAddOutcome {
    /// The add button: "Add · 180 kcal", "Add All 3 · 540 kcal"; with lines not found
    /// "Add 2 of 3 · 360 kcal".
    public static func buttonTitle(resolved: Int, total: Int, energy: String) -> String {
        if resolved < total { return "Add \(resolved) of \(total) · \(energy)" }
        return resolved == 1 ? "Add · \(energy)" : "Add All \(resolved) · \(energy)"
    }

    /// The footer under the lines: how to change a line, and what Return does. `inComposer`: Log
    /// Food's field at the bottom (iPhone, iPad) – only how to change a line, in one sentence: the
    /// hint under the meal or the strip's ↵ chip already says what Return does ("Return adds both",
    /// "Add 2 · 210 kcal ↵"), and the longer footer sat half under the field.
    public static func footer(resolved: Int, total: Int, isMac: Bool, inComposer: Bool = false) -> String {
        let tap = isMac ? "Click" : "Tap"
        if resolved == 0, total > 0 { return "\(tap) a line to search for it." }
        if inComposer { return "\(tap) a line to pick another food." }
        if resolved >= total { return "\(tap) a line to pick another food. Press Return to add everything." }
        let rest = total - resolved == 1 ? "the line not found stays" : "the lines not found stay"
        return "\(tap) a line to pick another food. Return adds the \(resolved) found; \(rest) in the search field."
    }

    /// The footer while lines go to Nina (round 9, the log sheet): what Return does, and how to
    /// change a line ("Click" on the Mac). `reviewsFirst` (round 10, Settings → AI → "Review before
    /// adding", on by default): Nina's suggestion – the foods found too – waits for Add, so nothing
    /// is "logged as shown". `inComposer`: as in `footer`, only how to change a line.
    public static func ninaFooter(isMac: Bool, reviewsFirst: Bool, inComposer: Bool = false) -> String {
        let tap = isMac ? "Click" : "Tap"
        if inComposer { return "\(tap) a line for other foods." }
        if reviewsFirst {
            return "Return sends it to Nina: she estimates the ones marked \u{2726}, and you see everything before it\u{2019}s added. \(tap) a line for other foods."
        }
        return "Return sends it to Nina: the foods found are logged as shown, and Nina adds the ones marked \u{2726} with estimated values. \(tap) a line for other foods."
    }

    /// How a line that found nothing is named: its food words ("Wurstsemmel"), else as typed.
    public static func missingName(_ item: QuickItem) -> String {
        let query = item.query.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? item.original.trimmingCharacters(in: .whitespaces) : query
    }

    /// What stays in the search field once the lines found are added: one line's food words
    /// ("Wurstsemmel" – a plain search, and Create a Food takes that name); several lines as typed,
    /// each with its amount ("1 Wurstsemmel, 2 Leberkäse"), to fix or search for one by one.
    public static func leftoverText(_ items: [QuickItem]) -> String {
        if items.count == 1, let item = items.first { return missingName(item) }
        return items.map { $0.original.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The end of the toast for lines not found: " · “Wurstsemmel” not found", " · 2 lines not
    /// found"; "" when everything was found.
    public static func missingNote(_ names: [String]) -> String {
        let named = names.filter { !$0.isEmpty }
        if named.count == 1, names.count == 1 { return " · \u{201C}\(named[0])\u{201D} not found" }
        if names.isEmpty { return "" }
        return names.count == 1 ? " · 1 line not found" : " · \(names.count) lines not found"
    }

    /// The toast after logging the lines found: "Added Skyr to Breakfast · 180 kcal", "Added 3 foods
    /// to Breakfast · 540 kcal", "Usual breakfast eaten as planned · 512 kcal" (the only line was a
    /// saved meal or food still planned there), "Banana eaten · 134 kcal" (a planned food eaten with
    /// another amount, `plansResized`), then what wasn't found. `names`: one per line logged;
    /// `destination` "to Breakfast" ("" leaves it out, as on the watch).
    public static func message(names: [String], plansEaten: Int, plansResized: Int = 0, verb: String, destination: String,
                               energy: String, missing: [String]) -> String {
        let label = names.count == 1 ? names[0] : "\(names.count) foods"
        let text: String
        if names.count == 1, plansEaten == 1 {
            text = plansResized > 0 ? "\(label) eaten · \(energy)" : "\(label) eaten as planned · \(energy)"
        } else if destination.isEmpty {
            text = "\(verb) \(label) · \(energy)"
        } else {
            text = "\(verb) \(label) \(destination) · \(energy)"
        }
        return text + missingNote(missing)
    }
}
