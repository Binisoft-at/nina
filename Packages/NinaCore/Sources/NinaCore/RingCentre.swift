import Foundation

// The middle of the watch's Today ring (round 10): the day type's emoji, the number left, "kcal
// left" and the activity bonus, sized to the inside of the innermost ring so no line reaches a
// ring. With Up next under it or at larger text the ring is small, and fixed smallest sizes put
// "kcal left" on the protein ring. Now each look is tried in turn – everything, then without the
// emoji (the Coach page and the complications show the day type), then without the bonus too –
// and the first that fits at `keptShare` of its usual sizes or more is taken; else the number and
// the words shrink together until they fit. Each line gets the ring's inside at its far edge as
// its widest, so a long number shrinks within the ring rather than over it. Where "kcal left"
// would be drawn below `smallestWords` (a small ring, Up next under it, larger text), the middle
// says just "left" / "over" – the ring is the kcal ring – and the number gets the room: the words
// stay at `smallestWords` (larger only where the number loses nothing by it), the number is sized
// by what is drawn (it may not shrink within its line), and the stack may sit a little below the
// centre (`offset`, up or down, nearest first, at most 3 % of the inside) so a long number gets
// the ring's wider middle – whichever offset draws the number largest. Drawn, that stack goes up
// by `lift`, so its letters – the digits' tops to the words' baseline – and not its lines sit
// around `offset` (the number's line leaves more room above its digits than "left" leaves below).

/// The layout of the middle of a ring, in points.
public struct RingCentre: Equatable, Sendable {
    public enum Part: String, Sendable {
        case emoji, number, words, bonus
    }

    /// One line of the stack.
    public struct Line: Equatable, Sendable {
        public var part: Part
        /// The font size.
        public var size: Double
        /// The line's height: its font size with the leading (`RingCentre.lineHeight`).
        public var height: Double
        /// The widest it may be: the ring's inside at the line's far edge, less a margin.
        public var width: Double
    }

    /// The day type's emoji on top (nil: no room, or none).
    public var emoji: Line?
    /// "890".
    public var number: Line
    /// How many ems the number takes (`ems`).
    public var numberEms: Double
    /// "kcal left" / "kcal over" – or "left" / "over" with `shortWords`.
    public var words: Line
    /// "+310 🔥" from activity (nil: no room, or none).
    public var bonus: Line?
    /// "left" / "over" instead of "kcal left" / "kcal over": the long words would be drawn below
    /// `smallestWords`.
    public var shortWords = false
    /// How far below the ring's centre the stack's centre sits (pt, negative: above; 0 with "kcal left").
    public var offset = 0.0
    /// How much higher than `offset` the stack is drawn (pt; 0 but for the number over "left" /
    /// "over" at `smallestWords`): its letters then sit around `offset` rather than its lines.
    /// Never more than the number's line has above its digits beyond the room `fit` gave it, so
    /// the number stays as clear of the ring as fitted.
    public var lift = 0.0

    /// The lines from the top.
    public var lines: [Line] {
        var lines: [Line] = []
        if let emoji { lines.append(emoji) }
        lines.append(number)
        lines.append(words)
        if let bonus { lines.append(bonus) }
        return lines
    }

    /// The whole stack's height.
    public var height: Double {
        lines.map(\.height).reduce(0, +)
    }

    /// The size the words are drawn at: their font size, or less where their line is narrower
    /// than they are at that size (the text shrinks to its line).
    public var wordsDrawnSize: Double {
        min(words.size, words.width / (shortWords ? Self.shortWordsEms : Self.longWordsEms))
    }

    /// The size the number is drawn at, the same way.
    public var numberDrawnSize: Double {
        numberEms > 0 ? min(number.size, number.width / numberEms) : number.size
    }

    /// A line's height per point of font size.
    public static let lineHeight = 1.2
    /// The usual size of "kcal left" and the bonus (the watch's caption).
    public static let wordsSize = 15.0
    /// A look with the emoji (or the bonus) is kept while it fits at this share of its sizes.
    public static let keptShare = 0.85
    /// How many ems "kcal left" / "kcal over" take in the watch's semibold – a little more than
    /// they do, so the text never has to shrink further than its line allows.
    public static let longWordsEms = 4.2
    /// The same for "left" / "over".
    public static let shortWordsEms = 2.3
    /// "kcal left" is never drawn smaller than this (pt); below it the middle says "left".
    public static let smallestWords = 10.0
    /// Where the letters sit in their lines, from the line's top per point of font size, as the
    /// watch draws them (measured in the screenshots): the digits' tops in the rounded bold, and
    /// the words' baseline. `layout` takes the letters from 0.2 down (`ink` 0.8), a little higher
    /// than the digits are – the room `lift` may use.
    public static let digitsTop = 0.29
    public static let wordsBaseline = 0.96

    /// The middle for a ring whose innermost ring leaves `inner` points inside; `number` is the
    /// number as shown, `bonus` the bonus line's text ("+310"), nil without one. "kcal left" where
    /// it is drawn at `smallestWords` or more, else "left" (`shortWords`).
    public static func fit(inner: Double, number: String, bonus: String? = nil, hasEmoji: Bool) -> RingCentre {
        let inner = max(inner, 1)
        let emojiPart = Spec(part: .emoji, size: max(12, inner * 0.16), ems: 1.25, ink: 1, shrink: 1)
        let numberPart = Spec(part: .number, size: max(20, inner * 0.3), ems: ems(number), ink: 0.8, shrink: 0.75)
        let bonusPart = bonus.map { (text: String) -> Spec in
            Spec(part: .bonus, size: wordsSize, ems: ems(text) + 1.4, ink: 0.8, shrink: 0.75)
        }
        /// The first look that fits at `keptShare` or more, each at the one of `offsets` that
        /// draws the number largest (of equals, the least).
        func pick(number numberPart: Spec, words wordsPart: Spec, offsets: [Double] = [0]) -> RingCentre {
            var looks: [[Spec]] = []
            if hasEmoji { looks.append([emojiPart, numberPart, wordsPart] + (bonusPart.map { [$0] } ?? [])) }
            if let bonusPart { looks.append([numberPart, wordsPart, bonusPart]) }
            looks.append([numberPart, wordsPart])
            for (index, look) in looks.enumerated() {
                var best: (centre: RingCentre, scale: Double)?
                for offset in offsets {
                    let scale = largestScale(look, inner: inner, offset: offset)
                    var placed = centre(layout(look, inner: inner, scale: scale, offset: offset).lines,
                                        number: numberPart, words: wordsPart)
                    placed.offset = offset
                    if let best, placed.numberDrawnSize <= best.centre.numberDrawnSize + 0.01 { continue }
                    best = (placed, scale)
                }
                if let best, best.scale >= keptShare || index == looks.count - 1 { return best.centre }
            }
            // Not reached: the last look is always taken.
            return centre(layout([numberPart, wordsPart], inner: inner, scale: 1).lines, number: numberPart, words: wordsPart)
        }
        let long = pick(number: numberPart, words: Spec(part: .words, size: wordsSize, ems: longWordsEms, ink: 0.8, shrink: 0.75))
        if long.wordsDrawnSize >= smallestWords { return long }
        // "left": the number sized by what is drawn (it doesn't shrink within its line), the stack
        // up to 3 % of the inside off the centre, in steps of 1 % (at 6 % it sat visibly low – about
        // 3 pt on the Today page – for less than a point more number). The words at
        // `smallestWords`, the number gets the rest …
        let wholeNumber = Spec(part: .number, size: numberPart.size, ems: numberPart.ems, ink: 0.8, shrink: 1)
        // Up or down, nearest first: of equal numbers the least move wins.
        let offsets = [0] + (1...3).flatMap { (step: Int) -> [Double] in
            [inner * 0.01 * Double(step), -inner * 0.01 * Double(step)]
        }
        var small = pick(number: wholeNumber, words: Spec(part: .words, size: smallestWords, ems: shortWordsEms,
                                                          ink: 0.8, shrink: 1, fixed: true), offsets: offsets)
        small.shortWords = true
        // Just the number over the words: drawn a little higher, so the digits' tops and the words'
        // baseline sit around `offset` – half of what the number's line has above its digits less
        // what the words' line has below its baseline. At most what the number's line has above its
        // digits beyond the 0.2 that `layout` leaves (its `ink` 0.8), so the digits stay where
        // `layout` measured the ring. (With the emoji on top, as placed.)
        if small.emoji == nil, small.bonus == nil {
            let numberFont = small.number.size
            let wordsFont = small.words.size
            let lettersLow = (digitsTop * numberFont + wordsBaseline * wordsFont - wordsFont * lineHeight) / 2
            small.lift = max(0, min(lettersLow, (digitsTop - (lineHeight - 0.8) / 2) * numberFont))
        }
        // … or the number and the words at one share of their usual sizes: where that draws the
        // number as large and the words larger, or the ring is too small for the words at
        // `smallestWords` under a larger number.
        // (Centred: on the smallest rings a moved stack would only trade the words' size for the
        // number's.)
        var together = pick(number: wholeNumber, words: Spec(part: .words, size: wordsSize, ems: shortWordsEms,
                                                             ink: 0.8, shrink: 0.75))
        together.shortWords = true
        let roomForBoth = together.wordsDrawnSize >= smallestWords
            && together.numberDrawnSize >= small.numberDrawnSize - 0.01
        return roomForBoth || small.numberDrawnSize < smallestWords ? together : small
    }

    /// Roughly how many ems `text` takes: digits and signs 0.62, separators 0.32.
    static func ems(_ text: String) -> Double {
        text.reduce(0) { (sum: Double, character: Character) -> Double in
            sum + (character.isNumber || character == "+" || character == "\u{2212}" ? 0.62 : 0.32)
        }
    }

    /// One line before it is placed: its usual size, its width in ems, the share of its height
    /// the letters take (the rest is leading), how far it may shrink within its width and whether
    /// it keeps its size at every scale (the short words).
    struct Spec {
        var part: Part
        var size: Double
        var ems: Double
        var ink: Double
        var shrink: Double
        var fixed = false

        func size(at scale: Double) -> Double {
            fixed ? size : size * scale
        }
    }

    /// The largest share (at most 1) of the usual sizes at which every line fits, the stack
    /// `offset` below the centre.
    static func largestScale(_ look: [Spec], inner: Double, offset: Double = 0) -> Double {
        if layout(look, inner: inner, scale: 1, offset: offset).fits { return 1 }
        var low = 0.2
        var high = 1.0
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if layout(look, inner: inner, scale: middle, offset: offset).fits {
                low = middle
            } else {
                high = middle
            }
        }
        return low
    }

    /// The lines stacked around a point `offset` below the ring's centre at `scale`, each as wide
    /// as the ring's inside at its letters' far edge; `fits` when every line's text (shrunk as far
    /// as it may) does.
    static func layout(_ look: [Spec], inner: Double, scale: Double, offset: Double = 0) -> (lines: [Line], fits: Bool) {
        let gap = max(1.5, inner * 0.04)
        let radius = inner / 2 - gap
        let total = look.map { $0.size(at: scale) * lineHeight }.reduce(0, +)
        var top = -total / 2 + offset
        var fits = radius > 0
        var lines: [Line] = []
        for spec in look {
            let size = spec.size(at: scale)
            let height = size * lineHeight
            let leading = (height - size * spec.ink) / 2
            let far = max(abs(top + leading), abs(top + height - leading))
            let width = 2 * max(0, radius * radius - far * far).squareRoot()
            if spec.ems * size * spec.shrink > width { fits = false }
            lines.append(Line(part: spec.part, size: size, height: height, width: width))
            top += height
        }
        return (lines, fits)
    }

    /// The placed lines as a centre (every look has the number and the words; `number` and
    /// `words` only stand in should one be missing).
    private static func centre(_ lines: [Line], number: Spec, words: Spec) -> RingCentre {
        func placed(_ spec: Spec) -> Line {
            lines.first { $0.part == spec.part }
                ?? Line(part: spec.part, size: spec.size, height: spec.size * lineHeight, width: 0)
        }
        return RingCentre(emoji: lines.first { $0.part == .emoji }, number: placed(number), numberEms: number.ems,
                          words: placed(words), bonus: lines.first { $0.part == .bonus })
    }
}
