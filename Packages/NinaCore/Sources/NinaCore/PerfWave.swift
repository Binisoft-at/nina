import Foundation

/// The totals of one *wave* of work – a save, a remote change or a launch and everything it
/// starts – and its App Log line (`PerfTrace` in Shared/Store measures; this adds up and writes):
/// `save → 3× refresh 162 ms, todaySnapshot 21 ms · 84 fetches · 183 ms main, 310 ms background`.
public struct PerfWave: Equatable, Sendable {
    public struct Part: Equatable, Sendable {
        public var name: String
        public var count: Int
        public var nanoseconds: UInt64

        public init(name: String, count: Int, nanoseconds: UInt64) {
            self.name = name
            self.count = count
            self.nanoseconds = nanoseconds
        }
    }

    /// What started it ("save", "remote", "launch"); the first one noted counts.
    public private(set) var cause: String?
    /// Measured intervals in the order they first ended.
    public private(set) var parts: [Part] = []
    public private(set) var fetches = 0
    public private(set) var mainNanoseconds: UInt64 = 0
    public private(set) var backgroundNanoseconds: UInt64 = 0

    public init() {}

    /// Nothing was measured (a wave without intervals writes no line).
    public var isEmpty: Bool { parts.isEmpty }

    public mutating func note(_ text: String) {
        if cause == nil, !text.isEmpty { cause = text }
    }

    /// Adds an interval. `outermost`: not inside another measured interval on the same thread –
    /// only those count in the main and background totals, so nesting isn't counted twice.
    public mutating func add(_ name: String, nanoseconds: UInt64, onMain: Bool, outermost: Bool = true) {
        if let index = parts.firstIndex(where: { $0.name == name }) {
            parts[index].count += 1
            parts[index].nanoseconds &+= nanoseconds
        } else {
            parts.append(Part(name: name, count: 1, nanoseconds: nanoseconds))
        }
        guard outermost else { return }
        if onMain { mainNanoseconds &+= nanoseconds } else { backgroundNanoseconds &+= nanoseconds }
    }

    public mutating func countFetch(_ count: Int = 1) {
        fetches += max(0, count)
    }

    /// "save → 3× refresh 162 ms, todaySnapshot 21 ms · 84 fetches · 162 ms main"; nil when empty.
    /// A nested interval (a snapshot inside a refresh) shows by itself and inside its outer one;
    /// the main and background totals count each moment once.
    public var line: String? {
        guard !isEmpty else { return nil }
        let intervals = parts.map { (part: Part) -> String in
            (part.count > 1 ? "\(part.count)× " : "") + "\(part.name) \(Self.ms(part.nanoseconds))"
        }.joined(separator: ", ")
        var time = ["\(Self.ms(mainNanoseconds)) main"]
        if backgroundNanoseconds > 0 { time.append("\(Self.ms(backgroundNanoseconds)) background") }
        let sections: [String] = [intervals, fetches > 0 ? "\(fetches) fetches" : nil, time.joined(separator: ", ")].compactMap { $0 }
        return "\(cause ?? "wave") → " + sections.joined(separator: " · ")
    }

    /// "162 ms" (whole milliseconds).
    public static func ms(_ nanoseconds: UInt64) -> String {
        "\(Int((Double(nanoseconds) / 1_000_000).rounded())) ms"
    }
}
