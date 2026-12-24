import Foundation
import Testing

/// Nina's voice (the buddy persona, docs/AI.md → Nina's voice): fixed texts never judge food or
/// put guilt on the person – no "cheat day", "guilt", "sin", "junk", "burn it off", "earn your …",
/// "make up for …", "discipline", "naughty" and the like. The lint reads the string literals (one-
/// and multi-line) in NinaCore's sources and in the app's, the shared, the watch's and the widgets'
/// sources; code and comments don't count.
///
/// A line can opt out with a comment saying why: `// voice-lint: allow <reason>`. The files below
/// may keep at most that many lines with a hit (fewer is fine – lower the number as you fix them).
struct VoiceLintTests {
    /// Lines with a hit allowed per file (path from the repository's root).
    static let allowed: [String: Int] = [
        // Ask Nina's limits and the evening summary's instructions name the words they forbid.
        "Packages/NinaCore/Sources/NinaCore/AIAssistant.swift": 5,
        "Packages/NinaCore/Sources/NinaCore/AIDayNote.swift": 3,
        // "cheatday" read as a refeed day in imported files: the person's own word, never shown.
        "Packages/NinaCore/Sources/NinaCore/WeightSignal.swift": 1,
    ]

    static let folders = ["Packages/NinaCore/Sources", "App/Sources", "Shared", "Watch/Sources", "Widgets/Sources"]

    /// Repo root: this file is Packages/NinaCore/Tests/NinaCoreTests/VoiceLintTests.swift.
    static let root: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }()

    static var hasSources: Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent("App/Sources", isDirectory: true).path)
    }

    @Test(.enabled(if: VoiceLintTests.hasSources, "needs the app's sources next to the package"))
    func fixedTextsDontJudgeFood() throws {
        var files = 0
        var problems: [String] = []
        for folder in VoiceLintTests.folders {
            for file in DesignLint.swiftFiles(in: VoiceLintTests.root.appendingPathComponent(folder, isDirectory: true)) {
                files += 1
                let path = DesignLint.relativePath(file, to: VoiceLintTests.root)
                let text = try String(contentsOf: file, encoding: .utf8)
                let hits = VoiceLint.hits(in: text)
                let budget = VoiceLintTests.allowed[path] ?? 0
                guard hits.count > budget else { continue }
                let lines = hits.map { "\(path):\($0.line): \($0.text)" }.joined(separator: "\n  ")
                problems.append("A word that judges food or blames the person (\(hits.count) found, \(budget) allowed)\n  \(lines)")
            }
        }
        #expect(files > 300)
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    // The lint's own rules.

    @Test func findsLoadedWordsInTexts() {
        #expect(VoiceLint.hits(in: #"Text("Your cheat day")"#).count == 1)
        #expect(VoiceLint.hits(in: #"let text = "Burn it off tomorrow""#).count == 1)
        #expect(VoiceLint.hits(in: #"let text = "You earned it – treat yourself""#).count == 1)
        #expect(VoiceLint.hits(in: #"let pace = "0.75 kg a week – needs more discipline""#).count == 1)
        #expect(VoiceLint.hits(in: #"let tip = "Don't make up for it by eating less""#).count == 1)
        #expect(VoiceLint.hits(in: #"let note = "Feeling guilty? Junk food happens.""#).count == 1)
    }

    @Test func leavesCodeCommentsAndPlainWordsAlone() {
        #expect(VoiceLint.hits(in: "let y = sin(angle) // a sin of the past").isEmpty)
        #expect(VoiceLint.hits(in: "let cheatDays = 0").isEmpty)
        #expect(VoiceLint.hits(in: #"let text = "No guilt" // voice-lint: allow a test"#).isEmpty)
        #expect(VoiceLint.hits(in: #"Text("No need to eat less tomorrow – just go back to your 2,400 kcal.")"#).isEmpty)
        #expect(VoiceLint.hits(in: #"Text("Shows the numbers behind it")"#).isEmpty)
        #expect(VoiceLint.hits(in: #"Text("Since \(day): \(count) meals, single foods and a sinus note")"#).isEmpty)
    }

    @Test func readsMultiLineStringsLineByLine() {
        let source = "let prompt = \"\"\"\nBe kind.\nNever say junk food.\n\"\"\"\nlet junk = 1"
        #expect(VoiceLint.hits(in: source).map(\.line) == [3])
    }
}

/// The checks behind `VoiceLintTests`, line by line.
enum VoiceLint {
    /// Words that judge food or put guilt on the person (case doesn't matter).
    static let words: [String] = [
        #"\bcheat"#, #"\bguilt"#, #"\bsinful\b"#, #"\ba sin\b"#, #"\bjunk\b"#, #"\bclean eating\b"#,
        #"\bburn (it |them |that )?off\b"#, #"\bwork (it |them |that )?off\b"#, #"\bearn(ed)? (your|it)\b"#,
        #"\bmake up for\b"#, #"\bnaughty\b"#, #"\btreat yourself\b"#, #"\bindulg"#, #"\bdiscipline"#,
        #"\bpunish"#, #"\bshame"#, #"\bashamed\b"#, #"\bbad (food|foods|day|days|meal|meals)\b"#,
        #"\byou failed\b"#, #"\bforbidden\b"#,
    ]

    // The patterns are constants: a mistake shows on the first run.
    static let patterns: [NSRegularExpression] = words.map { try! NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    /// A one-line string literal, escapes included.
    static let quoted = try! NSRegularExpression(pattern: ##""(?:[^"\\]|\\.)*""##)

    struct Hit: Equatable {
        let line: Int
        let text: String
    }

    static let delimiter = "\"\"\""

    /// The lines whose string literals hold a loaded word (`patterns`: the English list, or
    /// `VoiceLint.germanPatterns` for the check-in's German lines).
    static func hits(in source: String, patterns: [NSRegularExpression] = VoiceLint.patterns) -> [Hit] {
        var hits: [Hit] = []
        var inside = false
        for (index, raw) in source.components(separatedBy: "\n").enumerated() {
            let parts = raw.components(separatedBy: delimiter)
            var texts: [String] = []
            if inside {
                // In a multi-line string: everything up to its closing delimiter is text.
                texts = [parts.first ?? raw]
            } else if !raw.contains("voice-lint: allow") {
                let line = DesignLint.stripComment(raw).replacingOccurrences(of: delimiter, with: "")
                let range = NSRange(line.startIndex..., in: line)
                texts = quoted.matches(in: line, range: range).compactMap { match in
                    Range(match.range, in: line).map { String(line[$0]) }
                }
            }
            if (parts.count - 1) % 2 == 1 { inside.toggle() }
            if texts.contains(where: { isLoaded($0, patterns: patterns) }) {
                hits.append(Hit(line: index + 1, text: raw.trimmingCharacters(in: .whitespaces)))
            }
        }
        return hits
    }

    static func isLoaded(_ text: String, patterns: [NSRegularExpression] = VoiceLint.patterns) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return patterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }

    // MARK: German (round 10: the check-in's German lines, CallScriptTests)

    /// German words that judge food or put guilt on the person, and "too much" in both languages:
    /// a check-in asks whether something is missing, never whether it was too much.
    static let germanWords: [String] = [
        #"\bschummel"#, #"\bsünd(e|en|ig)"#, #"\bgesündigt\b"#, #"\bschuld"#, #"schlechtes gewissen"#, #"\bjunk"#,
        #"\babtrainier"#, #"\babarbeiten\b"#, #"\bverdient"#, #"\bwieder ?gut ?(zu ?)?mach"#, #"\bdisziplin"#, #"\bbestraf"#,
        #"\bstrafe\b"#, #"\bschäm"#, #"\bscham\b"#, #"\bverboten"#, #"\bversag"#, #"\bgönn dir\b"#, #"\bausrutscher"#,
        #"\bfress"#, #"\bböse"#, #"\bschlechte(s|n)? (essen|lebensmittel|tag|tage|mahlzeit|mahlzeiten)\b"#,
        #"\bzu viel\b"#, #"\btoo much\b"#, #"\bsündhaft"#, #"\bnasch(sünde|attacke)"#,
    ]

    static let germanPatterns: [NSRegularExpression] = germanWords.map {
        try! NSRegularExpression(pattern: $0, options: [.caseInsensitive])
    }
}
