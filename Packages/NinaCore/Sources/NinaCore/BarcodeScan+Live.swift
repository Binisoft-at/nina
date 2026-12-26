import Foundation

// The live camera's side of codes (the barcode sheet and the food camera; the camera itself is
// App/Sources/Add/BarcodeCamera.swift): which codes are read steadily enough to act on, how often
// the same codes reach the screen, the part of the picture the code reader looks at, and the
// camera's timing lines for the App Log ("perf"). Pure, tested.

extension BarcodeScan {
    /// A code is acted on once it was read this many times in a row …
    public static let steadyHits = 2
    /// … with no gap between two reads longer than this: one misread frame (part of an EAN-13 read
    /// as an EAN-8, a glint on the foil) never opens anything; a code held in view costs one more
    /// frame (about 1/30 s).
    public static let steadyGap: TimeInterval = 0.5
    /// The same steady codes reach the screen at most this often (a note in view stays fresh
    /// without the screen hearing from every frame – up to 30 a second).
    public static let liveRepeat: TimeInterval = 0.25
    /// A camera started before its sheet shows (`BarcodeCapture.warmUp`) stops again after this
    /// long unless a sheet took it over.
    public static let warmFor: TimeInterval = 3

    /// The codes the live camera has read steadily: `hits` times, no gap longer than `gap`.
    public struct SteadyCodes<Code: Hashable & Sendable>: Equatable, Sendable {
        public let hits: Int
        public let gap: TimeInterval
        private var sightings: [Code: Sighting] = [:]

        struct Sighting: Equatable, Sendable {
            var count: Int
            var last: Date
        }

        public init(hits: Int = BarcodeScan.steadyHits, gap: TimeInterval = BarcodeScan.steadyGap) {
            self.hits = max(1, hits)
            self.gap = max(0, gap)
        }

        /// One frame's codes: those of them read steadily by now, in the frame's order, each once.
        /// A code out of view longer than `gap` starts again from its next read.
        public mutating func saw(_ codes: [Code], at now: Date) -> [Code] {
            let gap = self.gap
            sightings = sightings.filter { now.timeIntervalSince($0.value.last) <= gap }
            var steady: [Code] = []
            var counted: Set<Code> = []
            for code in codes {
                guard counted.insert(code).inserted else { continue }
                var sighting = sightings[code] ?? Sighting(count: 0, last: now)
                sighting.count += 1
                sighting.last = now
                sightings[code] = sighting
                if sighting.count >= hits { steady.append(code) }
            }
            return steady
        }

        /// A new start of the camera: nothing read yet.
        public mutating func reset() {
            sightings = [:]
        }
    }

    /// What the live camera hands to the screen, frame by frame: a frame's steady codes when they
    /// changed, and the same codes again at most every `BarcodeScan.liveRepeat`.
    public struct LiveFeed<Code: Hashable & Sendable>: Equatable, Sendable {
        public private(set) var steady: SteadyCodes<Code>
        private var lastSent: Set<Code> = []
        private var lastSentAt: Date?

        public init(steady: SteadyCodes<Code> = SteadyCodes()) {
            self.steady = steady
        }

        /// One frame's codes in; the steady ones to hand on now – nil when none is steady yet or
        /// they are the ones handed on a moment ago.
        public mutating func frame(_ codes: [Code], at now: Date) -> [Code]? {
            let steadyCodes = steady.saw(codes, at: now)
            guard !steadyCodes.isEmpty else { return nil }
            let set = Set(steadyCodes)
            if set == lastSent, let sentAt = lastSentAt, now >= sentAt,
               now.timeIntervalSince(sentAt) < BarcodeScan.liveRepeat {
                return nil
            }
            lastSent = set
            lastSentAt = now
            return steadyCodes
        }

        /// A new start of the camera.
        public mutating func reset() {
            steady.reset()
            lastSent = []
            lastSentAt = nil
        }
    }

    /// A part of the camera's picture, 0…1 each way (the metadata output's rect of interest).
    public struct Area: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double

        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }

        /// The whole picture.
        public static let whole = Area(x: 0, y: 0, width: 1, height: 1)
    }

    /// Where the code reader looks: the part of the picture the preview shows (`visible`, as the
    /// preview layer converts its bounds), kept inside the picture – codes outside what the person
    /// sees are neither read nor acted on, and the reader has less to look at. The whole picture
    /// when the conversion gives nothing usable (no picture yet, a layer without size, a sliver):
    /// a reader that looks at too little would miss codes in plain view.
    public static func interest(_ visible: Area) -> Area {
        let values = [visible.x, visible.y, visible.width, visible.height]
        guard values.allSatisfy(\.isFinite) else { return .whole }
        // A negative width or height counts from the other side.
        let left = min(visible.x, visible.x + visible.width)
        let right = max(visible.x, visible.x + visible.width)
        let top = min(visible.y, visible.y + visible.height)
        let bottom = max(visible.y, visible.y + visible.height)
        let x0 = max(0, left), x1 = min(1, right)
        let y0 = max(0, top), y1 = min(1, bottom)
        guard x1 - x0 >= minimumInterest, y1 - y0 >= minimumInterest else { return .whole }
        // Never past the picture's edge, not even by a rounding error (the camera refuses a rect
        // of interest outside 0…1).
        var width = x1 - x0, height = y1 - y0
        if x0 + width > 1 { width = 1 - x0 }
        if y0 + height > 1 { height = 1 - y0 }
        let area = Area(x: x0, y: y0, width: width, height: height)
        // Practically all of it: the whole picture (no change worth making).
        if area.width >= 0.98, area.height >= 0.98 { return .whole }
        return area
    }

    /// The smallest side of a usable `interest` (a tenth of the picture).
    public static let minimumInterest = 0.1
}

// MARK: - Timing

/// The live camera's timing for the App Log ("perf"; the camera in BarcodeCamera.swift notes the
/// moments): how long the first picture took after the camera page showed – with how long the
/// camera's start took, or that it was started before the sheet showed – and how long the first
/// steady code took after that picture.
/// `Food camera: first picture 640 ms after the page showed (camera start 410 ms)`
/// `Food camera: code read 850 ms after the first picture`
public struct CameraTiming: Equatable, Sendable {
    /// "Food camera", "Barcode camera".
    public let name: String
    public private(set) var shownAt: Date?
    public private(set) var warmedAt: Date?
    /// How long the last start took on the camera's queue (nil: not known yet).
    public private(set) var startTook: TimeInterval?
    /// The camera was running already when it was asked to start.
    public private(set) var wasRunning = false
    public private(set) var pictureAt: Date?
    public private(set) var codeTold = false

    /// A warm start counts for a page that shows within this long after it.
    public static let warmCounts: TimeInterval = 5

    public init(name: String) {
        self.name = name
    }

    /// The camera was started before its sheet showed (`BarcodeCapture.warmUp`).
    public mutating func warmUp(at now: Date) {
        warmedAt = now
    }

    /// The camera page shows (the sheet opened, or back from a card): a new measurement.
    public mutating func pageShown(at now: Date) {
        shownAt = now
        startTook = nil
        wasRunning = false
        pictureAt = nil
        codeTold = false
    }

    /// The camera's start finished (`took` on its queue; `wasRunning`: it was running already).
    public mutating func started(took: TimeInterval, wasRunning: Bool) {
        startTook = max(0, took)
        self.wasRunning = wasRunning
    }

    /// The preview shows its first frame: the line for it, once per page.
    public mutating func picture(at now: Date) -> String? {
        guard pictureAt == nil, let shownAt else { return nil }
        pictureAt = now
        var details: [String] = []
        if let warmedAt, shownAt.timeIntervalSince(warmedAt) >= 0, shownAt.timeIntervalSince(warmedAt) <= Self.warmCounts {
            details.append("camera started \(Self.ms(shownAt.timeIntervalSince(warmedAt))) before the sheet")
        }
        if wasRunning {
            details.append("camera running already")
        } else if let startTook {
            details.append("camera start \(Self.ms(startTook))")
        }
        let tail = details.isEmpty ? "" : " (" + details.joined(separator: ", ") + ")"
        return "\(name): first picture \(Self.ms(now.timeIntervalSince(shownAt))) after the page showed" + tail
    }

    /// The first steady code since the picture showed: its line, once per page.
    public mutating func code(at now: Date) -> String? {
        guard !codeTold, let pictureAt else { return nil }
        codeTold = true
        return "\(name): code read \(Self.ms(now.timeIntervalSince(pictureAt))) after the first picture"
    }

    /// "640 ms" (whole milliseconds, never negative).
    public static func ms(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "0 ms" }
        return "\(Int((max(0, seconds) * 1000).rounded())) ms"
    }
}
