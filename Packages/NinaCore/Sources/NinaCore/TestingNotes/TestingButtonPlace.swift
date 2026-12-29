import Foundation

/// Where the floating testing button sits (iPhone and iPad): on the left or right side, at a height
/// between the top and the bottom of the free area. A drop snaps it to the nearer side; the height
/// is kept as a share of the free area, so the button stays in place across rotations and sizes.
/// Device-only (UserDefaults `nina.testing.buttonPlace`).
public struct TestingButtonPlace: Codable, Equatable, Sendable {
    public enum Side: String, Codable, Sendable {
        case leading, trailing
    }

    public var side: Side
    /// 0 = the top of the free area, 1 = its bottom.
    public var height: Double

    public init(side: Side, height: Double) {
        self.side = side
        self.height = height.isFinite ? min(1, max(0, height)) : TestingButtonPlace.standard.height
    }

    /// Right side, below the middle: clear of the title, the toolbar and the tab bar.
    public static let standard = TestingButtonPlace(side: .trailing, height: 0.62)
    public static let storageKey = "nina.testing.buttonPlace"

    /// The area the button may sit in: the size and the room kept free at each edge.
    public struct Area: Equatable, Sendable {
        public var width: Double
        public var height: Double
        public var top: Double
        public var leading: Double
        public var bottom: Double
        public var trailing: Double

        public init(width: Double, height: Double, top: Double = 0, leading: Double = 0, bottom: Double = 0, trailing: Double = 0) {
            self.width = width
            self.height = height
            self.top = top
            self.leading = leading
            self.bottom = bottom
            self.trailing = trailing
        }
    }

    /// The button's centre for a button of `diameter`, `margin` from the side.
    public func center(in area: Area, diameter: Double, margin: Double) -> (x: Double, y: Double) {
        let radius = diameter / 2
        let x = side == .leading ? area.leading + margin + radius : area.width - area.trailing - margin - radius
        let low = area.top + margin + radius
        let high = max(low, area.height - area.bottom - margin - radius)
        return (x, low + (high - low) * height)
    }

    /// The place for a button let go with its centre at (`x`, `y`).
    public static func dropped(x: Double, y: Double, in area: Area, diameter: Double, margin: Double) -> TestingButtonPlace {
        let radius = diameter / 2
        let side: Side = x < area.width / 2 ? .leading : .trailing
        let low = area.top + margin + radius
        let high = max(low, area.height - area.bottom - margin - radius)
        let share = high > low ? (y - low) / (high - low) : 0.5
        return TestingButtonPlace(side: side, height: share)
    }

    public func encoded() -> Data? {
        try? JSONEncoder().encode(self)
    }

    public static func decode(_ data: Data?) -> TestingButtonPlace {
        guard let data, let place = try? JSONDecoder().decode(TestingButtonPlace.self, from: data) else { return .standard }
        return TestingButtonPlace(side: place.side, height: place.height)
    }
}
