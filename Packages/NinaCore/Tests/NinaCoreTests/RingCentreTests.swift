import Foundation
import Testing
@testable import NinaCore

/// The middle of the watch's Today ring (round 10): the stack stays inside the innermost ring at
/// every ring size, keeps its usual sizes where there is room, drops the emoji before the
/// number has to shrink much, and says "left" where "kcal left" would be too small to read –
/// with the number drawn larger than the words, the stack a little low where that helps.
@Suite("Ring centre")
struct RingCentreTests {
    /// Every line's letters, shrunk as far as they may, lie inside the ring (less its margin),
    /// the stack `offset` below the centre.
    static func staysInside(_ centre: RingCentre, inner: Double, number: String, bonus: String?) -> Bool {
        let radius = inner / 2 - max(1.5, inner * 0.04)
        var top = -centre.height / 2 + centre.offset
        for line in centre.lines {
            let ems: Double
            let ink: Double
            let shrink: Double
            switch line.part {
            case .emoji: (ems, ink, shrink) = (1.25, 1, 1)
            // With "left" the number doesn't shrink within its line.
            case .number: (ems, ink, shrink) = (RingCentre.ems(number), 0.8, centre.shortWords ? 1 : 0.75)
            case .words: (ems, ink, shrink) = (centre.shortWords ? RingCentre.shortWordsEms : RingCentre.longWordsEms, 0.8, 0.75)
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
        #expect(dimmed.offset == 0)
        // Bright, with the day type: the emoji stays, everything a little smaller at most.
        let bright = RingCentre.fit(inner: 66, number: "890", hasEmoji: true)
        let emoji = bright.emoji
        #expect(emoji != nil)
        #expect(bright.number.size >= 20 * RingCentre.keptShare)
        #expect(bright.lines.map(\.part) == [.emoji, .number, .words])
        // The number at its usual size: the words keep theirs too, centred, as before.
        #expect(bright.number.size == 20)
        #expect(bright.words.size == RingCentre.wordsSize)
        #expect(bright.offset == 0)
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
                    // "kcal left" only where it is drawn at a readable size.
                    #expect(centre.shortWords || centre.wordsDrawnSize >= RingCentre.smallestWords)
                    // With "left" the number is never drawn smaller than the words; "kcal left" stays centred.
                    #expect(!centre.shortWords || centre.numberDrawnSize >= centre.wordsDrawnSize - 0.001)
                    #expect(centre.shortWords || centre.offset == 0)
                    // Never far off the centre: at 6 % of the inside the stack sat visibly low.
                    #expect(abs(centre.offset) <= inner * 0.03 + 0.001)
                    // Drawn a little higher only with "left", never by more than the number's line
                    // has above its digits beyond what `layout` left there.
                    #expect(centre.lift >= 0)
                    #expect(centre.shortWords || centre.lift == 0)
                    #expect(centre.emoji == nil || centre.lift == 0)
                    #expect(centre.lift <= (RingCentre.digitsTop - 0.2) * centre.number.size + 0.001)
                }
            }
        }
    }

    @Test func aSmallRingSaysLeftInReadableWords() {
        // The watch's Today page (about 42 pt inside) and a smaller ring (about 38 pt): "kcal left"
        // would be drawn at about 7 pt, so the middle says "left", and the number gets the room.
        // Sizes as drawn: the words' and the number's own sizes, or less where their line is narrower.
        for (inner, smallest) in [(41.6, 15.0), (37.7, 13.5)] {
            let centre = RingCentre.fit(inner: inner, number: "890", hasEmoji: true)
            #expect(centre.shortWords)
            #expect(centre.lines.map(\.part) == [.number, .words])
            #expect(centre.wordsDrawnSize >= RingCentre.smallestWords)
            #expect(centre.numberDrawnSize >= smallest, "\(inner) pt: \(centre.numberDrawnSize)")
            #expect(Self.staysInside(centre, inner: inner, number: "890", bonus: nil))
            let plain = RingCentre.fit(inner: inner, number: "890", hasEmoji: false)
            #expect(plain.shortWords, "\(inner) pt")
        }
        // Four digits, most of a day: the number stays the hero – larger than "left", the stack a
        // little below the centre where the ring is wider (at most 3 % of the inside: a little
        // smaller than at 6 %, but no longer visibly low). 40 pt: the large-text page (the workout
        // page about 41 pt), whose rings below 64 pt are drawn thinner (WatchRing) for a larger inside.
        for (inner, smallest) in [(41.6, 11.8), (40.0, 11.3), (37.7, 10.5)] {
            for number in ["1,190", "2,140"] {
                let centre = RingCentre.fit(inner: inner, number: number, hasEmoji: true)
                #expect(centre.shortWords)
                #expect(centre.lines.map(\.part) == [.number, .words])
                #expect(centre.numberDrawnSize >= smallest, "\(inner) pt, \(number): \(centre.numberDrawnSize)")
                #expect(centre.numberDrawnSize > centre.wordsDrawnSize)
                #expect(centre.wordsDrawnSize >= RingCentre.smallestWords)
                #expect(centre.offset > 0)
                #expect(Self.staysInside(centre, inner: inner, number: number, bonus: nil), "\(inner) pt, \(number)")
            }
        }
        // Room for the long words at a readable size: "kcal left" as before.
        let roomy = RingCentre.fit(inner: 74, number: "890", bonus: "+310", hasEmoji: true)
        #expect(!roomy.shortWords)
        #expect(roomy.wordsDrawnSize >= RingCentre.smallestWords)
        let dimmed = RingCentre.fit(inner: 66, number: "890", hasEmoji: false)
        #expect(!dimmed.shortWords)
        #expect(dimmed.wordsDrawnSize >= RingCentre.smallestWords)
    }

    @Test func theLettersSitAroundTheOffset() {
        // The Today page: "1,190" over "left", drawn about half a point higher than its lines, so
        // the digits' tops and the word's baseline – not the lines – sit around `offset`.
        let centre = RingCentre.fit(inner: 40.9, number: "1,190", hasEmoji: true)
        #expect(centre.shortWords)
        #expect(centre.lift > 0.3 && centre.lift < 0.8, "\(centre.lift)")
        let top = -centre.height / 2 + centre.offset - centre.lift
        let digitsTop = top + RingCentre.digitsTop * centre.number.size
        let baseline = top + centre.number.height + RingCentre.wordsBaseline * centre.words.size
        #expect(abs((digitsTop + baseline) / 2 - centre.offset) < 0.001)
        // Still a little low, where the ring is wider for the number – but not by more than 3 %.
        #expect(centre.offset > 0 && centre.offset <= 40.9 * 0.03 + 0.001)
        // "kcal left" is drawn where it is placed.
        let roomy = RingCentre.fit(inner: 74, number: "890", bonus: "+310", hasEmoji: true)
        #expect(roomy.lift == 0)
    }

    @Test func numbersAreMeasuredByTheirDigits() {
        #expect(RingCentre.ems("890") > RingCentre.ems("1,2"))
        #expect(abs(RingCentre.ems("1,260") - (4 * 0.62 + 0.32)) < 0.0001)
        #expect(RingCentre.ems("") == 0)
    }
}
