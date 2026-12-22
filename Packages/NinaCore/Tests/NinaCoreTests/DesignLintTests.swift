import Foundation
import Testing

/// The design lint (round 7): the app's views use Nina's tokens – `NinaColor`, `NinaFont` – not
/// system colours or raw values, so light, dark and Increase Contrast stay right everywhere and
/// the text grows the same way. It reads `App/Sources` (not the widget faces or the watch) and
/// fails on
/// - a raw colour: a hex literal (`0xFF8800`), `Color(hue:…)` or `Color(red:…)`,
/// - a system colour literal: `.orange`, `.green`, `.yellow`, `.red`, `.blue`, `.pink`, `.purple`
///   (also as `Color.red`),
/// - `.font(.caption…)` – use `NinaFont.note`, `.micro`, `.label` or `.unit`.
///
/// A line can opt out with a comment saying why: `// design-lint: allow Apple Health's heart`.
/// The files below had hits when the lint arrived; each may keep at most that many until it is
/// cleaned up (fewer is fine – lower the number, or drop the file, as you fix them).
struct DesignLintTests {
    /// Hits allowed per file (path under App/Sources) and rule.
    static let allowed: [String: [DesignLint.Rule: Int]] = [
        "Add/BarcodeLookupView.swift": [.caption: 1],
        "Add/FoodSearchView.swift": [.caption: 1],
        "Add/LogSheetParts.swift": [.caption: 1],
        "Coach/BodyPageBaseline.swift": [.caption: 2],
        // Apple Health's pink heart next to values read from Health.
        "Coach/BodyPageCards.swift": [.caption: 2, .systemColor: 1],
        "Coach/BodyPhotosCard.swift": [.caption: 1],
        "Coach/BodyPhotosCompare.swift": [.caption: 1],
        "Coach/BodyPhotosSession.swift": [.caption: 2],
        "Coach/BodyPhotosViewer.swift": [.caption: 1],
        "Coach/HealthBodyViews.swift": [.caption: 1, .systemColor: 3],
        "Coach/PlanEditor+Rows.swift": [.caption: 1],
        "Insights/WeightView.swift": [.caption: 9, .systemColor: 1],
        "Root/RootView.swift": [.caption: 1],
        "Settings/GoalsRows.swift": [.caption: 1],
        "Settings/GoalsView.swift": [.caption: 1],
        "Today/EntrySheets.swift": [.caption: 2, .systemColor: 1],
        "Today/TodayAccessory.swift": [.caption: 2],
        "Today/TodayHero.swift": [.caption: 1],
        "Tour/TourChapters.swift": [.caption: 1],
    ]

    /// Repo root: this file is Packages/NinaCore/Tests/NinaCoreTests/DesignLintTests.swift.
    static let appSources: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("App/Sources", isDirectory: true)
    }()

    static var hasAppSources: Bool {
        FileManager.default.fileExists(atPath: appSources.path)
    }

    @Test(.enabled(if: DesignLintTests.hasAppSources, "needs the app's sources next to the package"))
    func appViewsUseTheTokens() throws {
        let files = DesignLint.swiftFiles(in: DesignLintTests.appSources)
        #expect(files.count > 100)
        var problems: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            let path = DesignLint.relativePath(file, to: DesignLintTests.appSources)
            let hits = DesignLint.hits(in: text)
            for rule in DesignLint.Rule.allCases {
                let found = hits.filter { $0.rule == rule }
                let budget = DesignLintTests.allowed[path]?[rule] ?? 0
                guard found.count > budget else { continue }
                let lines = found.map { "\(path):\($0.line): \($0.text)" }.joined(separator: "\n  ")
                problems.append("\(rule.advice) (\(found.count) found, \(budget) allowed)\n  \(lines)")
            }
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }

    // The lint's own rules.

    @Test func findsRawColours() {
        #expect(DesignLint.hits(in: "let c = Color(hue: 0.3, saturation: 0.4, brightness: 0.9)").map(\.rule) == [.rawColor])
        #expect(DesignLint.hits(in: "Color(red: 1, green: 0, blue: 0)").map(\.rule) == [.rawColor])
        #expect(DesignLint.hits(in: "let hex: UInt32 = 0xFF8800").map(\.rule) == [.rawColor])
        // CGColor is drawing code (image rendering), not a view colour.
        #expect(DesignLint.hits(in: "context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))").isEmpty)
    }

    @Test func findsSystemColours() {
        #expect(DesignLint.hits(in: ".foregroundStyle(.yellow)").map(\.rule) == [.systemColor])
        #expect(DesignLint.hits(in: ".tint(.orange)").map(\.rule) == [.systemColor])
        #expect(DesignLint.hits(in: "Color.green.opacity(0.2)").map(\.rule) == [.systemColor])
        #expect(DesignLint.hits(in: ".foregroundStyle(NinaColor.favorite)").isEmpty)
        #expect(DesignLint.hits(in: "let name = \"photo.red\"").isEmpty)
        #expect(DesignLint.hits(in: "case .redo: break").isEmpty)
    }

    @Test func findsCaptionFonts() {
        #expect(DesignLint.hits(in: ".font(.caption)").map(\.rule) == [.caption])
        #expect(DesignLint.hits(in: ".font(.caption2.weight(.bold))").map(\.rule) == [.caption])
        #expect(DesignLint.hits(in: ".font(NinaFont.micro)").isEmpty)
    }

    @Test func commentsAndOptOuts() {
        #expect(DesignLint.hits(in: "// .foregroundStyle(.yellow) was the old star").isEmpty)
        #expect(DesignLint.hits(in: ".foregroundStyle(.pink) // design-lint: allow Apple Health's heart").isEmpty)
        #expect(DesignLint.hits(in: "Link(\"Help\", destination: URL(string: \"https://example.com\")!) .tint(.red)").count == 1)
        let text = "a\n.font(.caption)\nb"
        #expect(DesignLint.hits(in: text).map(\.line) == [2])
    }
}

/// The checks behind `DesignLintTests`, line by line.
enum DesignLint {
    enum Rule: String, CaseIterable, Hashable {
        case rawColor, systemColor, caption

        var advice: String {
            switch self {
            case .rawColor: "A raw colour in a view – add a token to NinaTheme.swift and use NinaColor"
            case .systemColor: "A system colour – use NinaColor (NinaColor.favorite for the star, NinaTone for states)"
            case .caption: ".font(.caption…) – use NinaFont.note, .micro, .label or .unit"
            }
        }
    }

    struct Hit: Equatable {
        let rule: Rule
        let line: Int
        let text: String
    }

    static let patterns: [(Rule, NSRegularExpression)] = [
        (.rawColor, regex(#"(?<![A-Za-z0-9_])Color\((hue|red):|0x[0-9A-Fa-f]{6}\b"#)),
        (.systemColor, regex(#"(?<![A-Za-z0-9_."])(Color)?\.(orange|green|yellow|red|blue|pink|purple)\b"#)),
        (.caption, regex(#"\.font\(\.caption"#)),
    ]

    static func regex(_ pattern: String) -> NSRegularExpression {
        // The patterns are constants: a mistake shows on the first run.
        try! NSRegularExpression(pattern: pattern)
    }

    static func hits(in text: String) -> [Hit] {
        var hits: [Hit] = []
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            if raw.contains("design-lint: allow") { continue }
            let line = stripComment(raw)
            let range = NSRange(line.startIndex..., in: line)
            for (rule, pattern) in patterns where pattern.firstMatch(in: line, range: range) != nil {
                hits.append(Hit(rule: rule, line: index + 1, text: raw.trimmingCharacters(in: .whitespaces)))
            }
        }
        return hits
    }

    /// The line without a `//` comment (one after ":" is a URL's, kept).
    static func stripComment(_ line: String) -> String {
        var search = line.startIndex
        while let found = line.range(of: "//", range: search..<line.endIndex) {
            if found.lowerBound > line.startIndex, line[line.index(before: found.lowerBound)] == ":" {
                search = found.upperBound
                continue
            }
            return String(line[..<found.lowerBound])
        }
        return line
    }

    static func swiftFiles(in folder: URL) -> [URL] {
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return [] }
        var files: [URL] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            files.append(url)
        }
        return files.sorted { $0.path < $1.path }
    }

    static func relativePath(_ file: URL, to folder: URL) -> String {
        let base = folder.standardizedFileURL.path
        let path = file.standardizedFileURL.path
        guard path.hasPrefix(base) else { return file.lastPathComponent }
        return String(path.dropFirst(base.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
