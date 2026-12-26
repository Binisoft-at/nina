import Foundation
import Testing
@testable import NinaCore

/// The live camera's codes: read twice in a row before anything acts on them, handed to the
/// screen only when they change (or a few times a second while they stay), the part of the
/// picture the reader looks at, and the camera's timing lines. Codes are made up.
@Suite("Barcode camera, live")
struct BarcodeScanLiveTests {
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func at(_ seconds: TimeInterval) -> Date {
        start.addingTimeInterval(seconds)
    }

    func close(_ lhs: BarcodeScan.Area, _ rhs: BarcodeScan.Area) -> Bool {
        [lhs.x - rhs.x, lhs.y - rhs.y, lhs.width - rhs.width, lhs.height - rhs.height].allSatisfy { abs($0) < 1e-9 }
    }

    // MARK: Steady codes

    @Test func aCodeCountsFromItsSecondReadInARow() {
        var steady = BarcodeScan.SteadyCodes<String>()
        #expect(steady.saw(["9501101542112"], at: at(0)).isEmpty)
        #expect(steady.saw(["9501101542112"], at: at(0.033)) == ["9501101542112"])
        // It stays steady while it stays in view.
        #expect(steady.saw(["9501101542112"], at: at(0.066)) == ["9501101542112"])
    }

    @Test func oneMisreadFrameNeverCounts() {
        var steady = BarcodeScan.SteadyCodes<String>()
        // An EAN-8 read once out of part of an EAN-13, between reads of the real code.
        #expect(steady.saw(["9501101542112"], at: at(0)).isEmpty)
        #expect(steady.saw(["96385074"], at: at(0.033)).isEmpty)
        #expect(steady.saw(["9501101542112"], at: at(0.066)) == ["9501101542112"])
        #expect(steady.saw(["9501101542112"], at: at(0.1)) == ["9501101542112"])
        // The misread one, long gone, starts again.
        #expect(steady.saw(["96385074"], at: at(1)).isEmpty)
    }

    @Test func aGapStartsTheCountAgain() {
        var steady = BarcodeScan.SteadyCodes<String>()
        #expect(steady.saw(["4006381333931"], at: at(0)).isEmpty)
        #expect(steady.saw(["4006381333931"], at: at(0.6)).isEmpty)
        #expect(steady.saw(["4006381333931"], at: at(0.9)) == ["4006381333931"])
        steady.reset()
        #expect(steady.saw(["4006381333931"], at: at(1)).isEmpty)
    }

    @Test func aFrameCountsEachCodeOnceAndKeepsItsOrder() {
        var steady = BarcodeScan.SteadyCodes<String>()
        #expect(steady.saw(["a", "a", "b"], at: at(0)).isEmpty)
        #expect(steady.saw(["b", "a", "b"], at: at(0.03)) == ["b", "a"])
        var once = BarcodeScan.SteadyCodes<String>(hits: 1)
        #expect(once.saw(["a"], at: at(0)) == ["a"])
        // Odd settings stay usable.
        let odd = BarcodeScan.SteadyCodes<String>(hits: 0, gap: -1)
        #expect(odd.hits == 1)
        #expect(odd.gap == 0)
    }

    // MARK: What reaches the screen

    @Test func theScreenHearsOfChangesAndOfTheSameCodesAFewTimesASecond() {
        var feed = BarcodeScan.LiveFeed<String>()
        #expect(feed.frame(["x"], at: at(0)) == nil)
        #expect(feed.frame(["x"], at: at(0.03)) == ["x"])
        // The same code a frame later: nothing new.
        #expect(feed.frame(["x"], at: at(0.06)) == nil)
        #expect(feed.frame(["x"], at: at(0.2)) == nil)
        // A little later again, so a note in view stays fresh.
        #expect(feed.frame(["x"], at: at(0.3)) == ["x"])
        // Another code joins: at once once it is steady.
        #expect(feed.frame(["x", "y"], at: at(0.33)) == nil)
        #expect(feed.frame(["y", "x"], at: at(0.36)) == ["y", "x"])
        // The same two in another order are the same codes.
        #expect(feed.frame(["x", "y"], at: at(0.4)) == nil)
        // Nothing steady: nothing.
        #expect(feed.frame([], at: at(0.5)) == nil)
        feed.reset()
        #expect(feed.frame(["x"], at: at(0.6)) == nil)
        #expect(feed.frame(["x"], at: at(0.63)) == ["x"])
    }

    @Test func aFoodCodeHeldInViewReachesTheSheetOnItsSecondFrame() {
        var feed = BarcodeScan.LiveFeed<FoodCode>()
        let product = FoodCode.read("9501101542112", symbology: .linear)
        var live = PhotoLiveCodes()
        let first = feed.frame([product], at: at(0)).map { live.saw($0, at: at(0)) }
        #expect(first == nil)
        let second = feed.frame([product], at: at(0.033)).map { live.saw($0, at: at(0.033)) }
        #expect(second == .act(product))
    }

    // MARK: Where the reader looks

    @Test func theReaderLooksWhereThePreviewShows() {
        // A form row shows the middle 40 % of a portrait picture.
        let row = BarcodeScan.Area(x: 0.3, y: 0, width: 0.4, height: 1)
        #expect(close(BarcodeScan.interest(row), row))
        // A negative size counts from the other side; anything outside the picture is cut off.
        #expect(close(BarcodeScan.interest(BarcodeScan.Area(x: 0.7, y: 1, width: -0.4, height: -1)), row))
        let cut = BarcodeScan.interest(BarcodeScan.Area(x: -0.2, y: 0.1, width: 0.7, height: 1.5))
        #expect(close(cut, BarcodeScan.Area(x: 0, y: 0.1, width: 0.5, height: 0.9)))
    }

    @Test func theReadersPartNeverReachesPastThePicture() {
        for step in 0...97 {
            let start = Double(step) / 100
            for visible in [BarcodeScan.Area(x: start, y: start, width: 1, height: 1),
                            BarcodeScan.Area(x: start, y: 0.1, width: 0.7, height: 0.9),
                            BarcodeScan.Area(x: 1, y: 1, width: -(1 - start), height: -0.3)] {
                let area = BarcodeScan.interest(visible)
                #expect(area.x >= 0 && area.y >= 0 && area.width > 0 && area.height > 0)
                #expect(area.x + area.width <= 1 && area.y + area.height <= 1)
            }
        }
    }

    @Test func nothingUsableMeansTheWholePicture() {
        #expect(BarcodeScan.interest(BarcodeScan.Area(x: 0, y: 0, width: 0, height: 0)) == .whole)
        #expect(BarcodeScan.interest(BarcodeScan.Area(x: 0.5, y: 0.5, width: 0.05, height: 0.5)) == .whole)
        #expect(BarcodeScan.interest(BarcodeScan.Area(x: .nan, y: 0, width: 1, height: 1)) == .whole)
        #expect(BarcodeScan.interest(BarcodeScan.Area(x: 0, y: 0, width: .infinity, height: 1)) == .whole)
        #expect(BarcodeScan.interest(BarcodeScan.Area(x: 2, y: 2, width: 1, height: 1)) == .whole)
        // Practically all of it: the whole picture.
        #expect(BarcodeScan.interest(BarcodeScan.Area(x: 0.005, y: 0, width: 0.99, height: 1)) == .whole)
    }

    // MARK: Timing

    @Test func theFirstPictureAndTheFirstCodeAreTimedOncePerPage() {
        var timing = CameraTiming(name: "Food camera")
        // No page yet: nothing to time.
        #expect(timing.picture(at: at(0)) == nil)
        #expect(timing.code(at: at(0)) == nil)
        timing.pageShown(at: at(1))
        timing.started(took: 0.41, wasRunning: false)
        #expect(timing.picture(at: at(1.64)) == "Food camera: first picture 640 ms after the page showed (camera start 410 ms)")
        #expect(timing.picture(at: at(2)) == nil)
        #expect(timing.code(at: at(2.49)) == "Food camera: code read 850 ms after the first picture")
        #expect(timing.code(at: at(3)) == nil)
        // Back from a card: timed again.
        timing.pageShown(at: at(10))
        #expect(timing.code(at: at(10.1)) == nil)
        #expect(timing.picture(at: at(10.3)) == "Food camera: first picture 300 ms after the page showed")
    }

    @Test func aCameraStartedBeforeTheSheetSaysSo() {
        var timing = CameraTiming(name: "Food camera")
        timing.warmUp(at: at(0))
        timing.pageShown(at: at(0.45))
        timing.started(took: 0.002, wasRunning: true)
        #expect(timing.picture(at: at(0.57))
            == "Food camera: first picture 120 ms after the page showed (camera started 450 ms before the sheet, camera running already)")
        // A warm start long before doesn't count.
        timing.pageShown(at: at(60))
        #expect(timing.picture(at: at(60.5)) == "Food camera: first picture 500 ms after the page showed")
        #expect(CameraTiming.ms(-1) == "0 ms")
        #expect(CameraTiming.ms(.nan) == "0 ms")
        #expect(CameraTiming.ms(1.2344) == "1234 ms")
    }
}
