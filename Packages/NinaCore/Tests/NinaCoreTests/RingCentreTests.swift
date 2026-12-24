import Foundation
import Testing
@testable import NinaCore

/// The middle of the watch's Today ring (round 10): the stack stays inside the innermost ring at
/// every ring size, keeps its usual sizes where there is room, and drops the emoji before the
/// number has to shrink much.
@Suite("Ring centre")
struct RingCentreTests {
    /// Every line's letters, shrunk as far as they may, lie inside the ring (less its margin).
    static func staysInside(_ centre: RingCentre, inner: Double, number: String, bonus: String?) -> Bool {
        let radius = inner / 2 - max(1.5, inner * 0.04)
        var top = -centre.height / 2
        for line in centre.lines {
            let ems: Double
            let ink: Double
            let shrink: Double
            switch line.part {
            case .emoji: (ems, ink, shrink) = (1.25, 1, 1)
            case .number: (ems, ink, shrink) = (RingCentre.ems(number), 0.8, 0.75)
            case .words: (ems, ink, shrink) = (3.7, 0.8, 0.75)
            case .bonus: (ems, ink, shrink) = (RingCentre.ems(bonus ?? "") + 1.4, 0.8, 0.75)
            }
            let leading = (line.height - line.size * ink) / 2
            let far = max(abs(top + leading), abs(top + line.height - leading))
            let half = ems * line.size * shrink / 2
            if (far * far + half * half).squareRoot() > radius + 0.001 { return false }
            if line.width > 2 * radius + 0.001 { return false }
            top += line.height
        }
        return true
    }

    @Test func aSmallRingKeepsEverythingInside() {
        // The 62 pt ring with Up next under it: about 40 pt inside the protein ring.
        let centre = RingCentre.fit(inner: 40, number: "890", hasEmoji: true)
        #expect(centre.emoji == nil)
        #expect(centre.number.size < 20)
        #expect(centre.number.size > 12)
        #expect(centre.words.size < RingCentre.wordsSize)
        #expect(centre.height < 40)
        #expect(Self.staysInside(centre, inner: 40, number: "890", bonus: nil))
    }

    @Test func roomKeepsTheUsualSizes() {
        // The dimmed screen's big three rings: no emoji, no bonus – as before.
        let dimmed = RingCentre.fit(inner: 66, number: "890", hasEmoji: false)
        #expect(dimmed.number.size == 20)
        #expect(dimmed.words.size == RingCentre.wordsSize)
        #expect(dimmed.emoji == nil)
        #expect(dimmed.bonus == nil)
        // Bright, with the day type: the emoji stays, everything a little smaller at most.
        let bright = RingCentre.fit(inner: 66, number: "890", hasEmoji: true)
        let emoji = bright.emoji
        #expect(emoji != nil)
        #expect(bright.number.size >= 20 * RingCentre.keptShare)
        #expect(bright.lines.map(\.part) == [.emoji, .number, .words])
        #expect(Self.staysInside(bright, inner: 66, number: "890", bonus: nil))
    }

    @Test func theEmojiGoesBeforeTheBonus() {
        // Four lines don't fit 74 pt; without the emoji the bonus does, at nearly its size.
        let centre = RingCentre.fit(inner: 74, number: "890", bonus: "+310", hasEmoji: true)
        #expect(centre.emoji == nil)
        #expect(centre.lines.map(\.part) == [.number, .words, .bonus])
        #expect(centre.number.size >= 20 * RingCentre.keptShare)
        #expect(Self.staysInside(centre, inner: 74, number: "890", bonus: "+310"))
        // A small ring has room for neither.
        let small = RingCentre.fit(inner: 44, number: "890", bonus: "+310", hasEmoji: true)
        #expect(small.emoji == nil)
        #expect(small.bonus == nil)
    }

    @Test func everyRingSizeStaysInside() {
        for inner in stride(from: 30.0, through: 130.0, by: 2.0) {
            for number in ["5", "890", "1,260", "12,345"] {
                for (bonus, emoji) in [(nil, false), (nil, true), ("+310", true)] as [(String?, Bool)] {
                    let centre = RingCentre.fit(inner: inner, number: number, bonus: bonus, hasEmoji: emoji)
                    #expect(Self.staysInside(centre, inner: inner, number: number, bonus: bonus),
                            "\(inner) pt, \(number), bonus \(bonus ?? "none"), emoji \(emoji)")
                    #expect(centre.number.size <= max(20, inner * 0.3))
                }
            }
        }
    }

    @Test func numbersAreMeasuredByTheirDigits() {
        #expect(RingCentre.ems("890") > RingCentre.ems("1,2"))
        #expect(abs(RingCentre.ems("1,260") - (4 * 0.62 + 0.32)) < 0.0001)
        #expect(RingCentre.ems("") == 0)
    }
}
