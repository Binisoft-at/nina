import Foundation
import Testing
@testable import NinaCore

/// Round 10: the food camera's flow – whether Nina may read a photo here (an older consent asks
/// again), the live camera's codes (act once, notes that don't flicker, a code turned away from),
/// the sheet's steps and fallbacks (a link's card before it opens, the photo of a label for a
/// barcode nobody knows), and the photo's temp files. Codes and values are made up.
@Suite("Photo log flow")
struct PhotoLogFlowTests {
    static let label = NutritionLabelText.Reading(per100: NutrientValues([.energy: 250, .fat: 9, .carbs: 31, .protein: 10]),
                                                  lines: [.energy, .fat, .carbs, .protein], confidence: .medium)
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    // MARK: Nina on this device

    @Test func aMealPhotoNeedsWhatAskNinaNeeds() {
        let current = AIAssistant.consentVersion
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: true, consentVersion: current, hasModel: true) == .ready)
        #expect(PhotoRoute.AIState.device(aiEnabled: false, hasKey: true, consentVersion: current, hasModel: true) == .off)
        #expect(PhotoRoute.AIState.device(aiEnabled: true, available: false, hasKey: true, consentVersion: current,
                                          hasModel: true) == .unavailable)
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: false, consentVersion: nil, hasModel: false) == .needsKey)
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: true, consentVersion: nil, hasModel: true) == .needsConsent)
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: true, consentVersion: current, hasModel: false) == .needsModel)
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: true, consentVersion: current + 1, hasModel: true) == .ready)
    }

    @Test func anOlderConsentAsksAgain() {
        let older = AIAssistant.consentVersion - 1
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: true, consentVersion: older, hasModel: true) == .needsConsent)
        #expect(PhotoRoute.AIState.device(aiEnabled: true, hasKey: true, consentVersion: 2, hasModel: true, required: 3) == .needsConsent)
        #expect(PhotoRoute.AIState.needsConsent.needsSetUp)
        #expect(!PhotoRoute.AIState.off.needsSetUp)
        #expect(!PhotoRoute.AIState.ready.needsSetUp)
        // The route then offers setting Nina up, and search.
        let route = PhotoRoute.plan(codes: [], label: nil, ai: .needsConsent)
        #expect(route.steps == [.setUpAI(.needsConsent), .search])
        #expect(PhotoRoute.headline(route.first) == "To read a meal photo, set up Ask Nina")
    }

    // MARK: The live camera

    @Test func aProductIsActedOnOnce() {
        var live = PhotoLiveCodes()
        let product = FoodCode.read("9501101542112", symbology: .linear)
        #expect(live.saw([product], at: start) == .act(product))
        #expect(live.isPaused)
        #expect(live.saw([product], at: start.addingTimeInterval(0.1)) == .none)
        live.resume()
        #expect(live.saw([product], at: start.addingTimeInterval(1)) == .act(product))
    }

    @Test func aCodeTurnedAwayFromIsIgnored() {
        var live = PhotoLiveCodes()
        let product = FoodCode.read("9501101542112", symbology: .linear)
        #expect(live.saw([product], at: start) == .act(product))
        // "Not right? Take a photo instead": the same barcode in view doesn't open the card again.
        live.resume(ignoring: product)
        #expect(live.saw([product], at: start.addingTimeInterval(1)) == .none)
        #expect(live.ignored == [product])
        let other = FoodCode.read("4006381333931", symbology: .linear)
        #expect(live.saw([product, other], at: start.addingTimeInterval(2)) == .act(other))
    }

    @Test func aShowOnlyLinkShowsItsCardAndOneThatChangesDataIsOnlyNamed() {
        var live = PhotoLiveCodes()
        let today = FoodCode.read("nina://today", symbology: .qr)
        // Acted on once – its card shows, with Open; nothing opens without that tap.
        #expect(live.saw([today], at: start) == .act(today))
        #expect(live.saw([today], at: start.addingTimeInterval(0.1)) == .none)
        let flow = PhotoLogFlow(live: today)
        #expect(flow.stage == .link(.today(day: nil)))
        #expect(PhotoRoute.headline(flow.step) == "A Nina link")
        #expect(flow.message == "Opens Today.")
        #expect(PhotoLogFlow.openLink == "Open")
        // "Take Another Photo" on the card: the same code in view doesn't bring the card back.
        live.resume(ignoring: today)
        #expect(live.saw([today], at: start.addingTimeInterval(1)) == .none)
        var other = PhotoLiveCodes()
        let water = FoodCode.read("nina://water?ml=250", symbology: .qr)
        guard case .closedLink = water else {
            Issue.record("water should be closed")
            return
        }
        #expect(other.saw([water], at: start) == .hint(water))
        #expect(!other.isPaused)
        #expect(water.liveHint == "Nina doesn't open this link from the camera")
    }

    @Test func aLinkToTheCameraItselfIsNothing() {
        var live = PhotoLiveCodes()
        let camera = FoodCode.read("nina://photo", symbology: .qr)
        #expect(live.saw([camera], at: start) == .none)
        #expect(live.hint == nil)
    }

    @Test func aNoteStaysWhileTheCodeIsInViewAndALittleAfter() {
        var live = PhotoLiveCodes()
        let menu = FoodCode.read("https://example.com/menu", symbology: .qr)
        #expect(live.saw([menu], at: start) == .hint(menu))
        #expect(live.hint == menu)
        // Seen again: nothing new to draw.
        #expect(live.saw([menu], at: start.addingTimeInterval(0.5)) == .none)
        // Gone from the picture: the note stays a moment, then goes.
        #expect(live.saw([], at: start.addingTimeInterval(1)) == .none)
        #expect(live.tick(at: start.addingTimeInterval(2.9)) == .none)
        #expect(live.tick(at: start.addingTimeInterval(3.1)) == .clearHint)
        #expect(live.hint == nil)
        #expect(live.tick(at: start.addingTimeInterval(9)) == .none)
    }

    @Test func theNoteDoesntSwapBetweenTwoCodesInView() {
        var live = PhotoLiveCodes()
        let menu = FoodCode.read("https://example.com/menu", symbology: .qr)
        let wifi = FoodCode.read("WIFI:S:Kitchen;T:WPA;P:made-up;;", symbology: .qr)
        #expect(live.saw([menu, wifi], at: start) == .hint(menu))
        // The camera reports them in another order now and then: the note stays.
        #expect(live.saw([wifi, menu], at: start.addingTimeInterval(0.1)) == .none)
        #expect(live.saw([wifi], at: start.addingTimeInterval(0.2)) == .hint(wifi))
        #expect(live.saw([menu, wifi], at: start.addingTimeInterval(0.3)) == .none)
        #expect(live.hint == wifi)
        // A code that counts for more takes the note over.
        let water = FoodCode.read("nina://water?ml=250", symbology: .qr)
        #expect(live.saw([wifi, water], at: start.addingTimeInterval(0.4)) == .hint(water))
    }

    @Test func aProductWinsOverANoteInTheSameFrame() {
        var live = PhotoLiveCodes()
        let menu = FoodCode.read("https://example.com/menu", symbology: .qr)
        let product = FoodCode.read("9501101542112", symbology: .linear)
        #expect(live.saw([menu], at: start) == .hint(menu))
        #expect(live.saw([menu, product], at: start.addingTimeInterval(0.2)) == .act(product))
        #expect(live.hint == nil)
    }

    // MARK: The sheet's steps

    @Test func aBarcodeNobodyKnowsFallsBackToTheLabelThenNina() {
        let route = PhotoRoute.plan(codes: [PhotoRoute.Code(.product("9501101542112"), area: 0.05)], label: Self.label, ai: .ready)
        var flow = PhotoLogFlow(route: route)
        #expect(flow.hasPhoto)
        #expect(flow.stage == .lookingUp("9501101542112"))
        let note = PhotoLogFlow.lookupNote("Open Food Facts doesn't know this barcode", next: .label(Self.label))
        #expect(note == "Open Food Facts doesn't know this barcode – here's what the label says.")
        // The label's card keeps the barcode: the food saved from it is found by that code next time.
        #expect(flow.barcode == "9501101542112")
        #expect(flow.moveOn(because: note) == .card(.label(Self.label, barcode: "9501101542112")))
        guard case .card(let card) = flow.stage else {
            Issue.record("expected the label's card")
            return
        }
        #expect(card.draftToSave(name: "Test crackers")?.barcode == "9501101542112")
        #expect(flow.note == note)
        #expect(flow.offersNina)
        #expect(flow.moveOn() == .nina)
        #expect(flow.note == note)
        #expect(flow.moveOn() == .search)
        #expect(flow.moveOn() == .search)
    }

    @Test func aLabelWithoutABarcodeSavesNone() {
        let flow = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: Self.label, ai: .ready))
        #expect(flow.barcode == "")
        #expect(flow.stage == .card(.label(Self.label)))
        #expect(PhotoLogFlow.stage(for: .label(Self.label)) == .card(.label(Self.label)))
        // A live product's lookup knows its code too (nothing to read from a label there).
        #expect(PhotoLogFlow(live: .product("9501101542112")).barcode == "9501101542112")
        #expect(PhotoLogFlow(live: FoodCode.read("nina://today", symbology: .qr)).barcode == "")
    }

    @Test func askNinaInsteadSkipsAhead() {
        let route = PhotoRoute.plan(codes: [PhotoRoute.Code(.product("9501101542112"), area: 0.05)], label: Self.label, ai: .ready)
        var flow = PhotoLogFlow(route: route)
        #expect(flow.jump(to: .ai) == .nina)
        #expect(flow.route.steps == [.ai, .search])
        #expect(!flow.offersNina)
        // A step that isn't there changes nothing.
        #expect(flow.jump(to: .label(Self.label)) == .nina)
    }

    @Test func aLiveCodeHasNoPhotoToFallBackOn() {
        var flow = PhotoLogFlow(live: .product("9501101542112"))
        #expect(!flow.hasPhoto)
        #expect(flow.stage == .lookingUp("9501101542112"))
        #expect(!flow.offersNina)
        // Nobody knows it: a photo of its label next (no Nina without a photo), then search.
        #expect(flow.moveOn(because: "Open Food Facts doesn't know this barcode") == .labelPhoto("9501101542112"))
        #expect(flow.note == "Open Food Facts doesn't know this barcode")
        #expect(!flow.offersNina)
        #expect(flow.moveOn() == .search)
        #expect(flow.note == "Open Food Facts doesn't know this barcode")
        let link = PhotoLogFlow(live: FoodCode.read("nina://today", symbology: .qr))
        #expect(link.stage == .link(.today(day: nil)))
        #expect(link.route.steps == [.link(.today(day: nil)), .search])
    }

    // MARK: A barcode nobody knows: the photo of its label

    @Test func anUnknownLiveBarcodeAsksForTheLabelAndCarriesTheCode() {
        let code = "9501101542112"
        var live = PhotoLogFlow(live: .product(code))
        let note = PhotoLogFlow.lookupNote("Open Food Facts doesn't know \(code) yet.", next: .labelPhoto(code))
        #expect(note == "Open Food Facts doesn't know \(code) yet.")
        #expect(live.moveOn(because: note) == .labelPhoto(code))
        #expect(PhotoLogFlow.title(for: live.stage) == "Barcode")
        #expect(live.message?.hasPrefix("Open Food Facts doesn't know \(code) yet. Photograph the nutrition table") == true)
        // The photo of the label (no barcode on it): the label's card keeps the carried barcode,
        // so the food saved from it is found by that code at the next scan.
        let labelPhoto = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: Self.label, ai: .ready), labelFor: code)
        #expect(labelPhoto.hasPhoto)
        #expect(labelPhoto.barcode == code)
        #expect(labelPhoto.stage == .card(.label(Self.label, barcode: code)))
        guard case .card(let card) = labelPhoto.stage else {
            Issue.record("expected the label's card")
            return
        }
        #expect(card.draftToSave(name: "Test crackers")?.barcode == code)
        #expect(labelPhoto.offersNina)
    }

    @Test func theSameBarcodeOnTheLabelPhotoIsntLookedUpAgain() {
        let code = "012345678905"
        let codes = [PhotoRoute.Code(.product("0012345678905"), area: 0.05)]
        let flow = PhotoLogFlow(route: PhotoRoute.plan(codes: codes, label: Self.label, ai: .ready), labelFor: code)
        // The same product in its EAN-13 form: straight to the label, the photo's form kept.
        #expect(flow.route.steps == [.label(Self.label), .ai, .search])
        #expect(flow.barcode == "0012345678905")
        #expect(PhotoLogFlow.sameBarcode("0012345678905", code))
        #expect(PhotoLogFlow.sameBarcode(code, code))
        #expect(!PhotoLogFlow.sameBarcode(code, "9501101542112"))
    }

    @Test func anotherBarcodeOnTheLabelPhotoWins() {
        let carried = "9501101542112"
        let codes = [PhotoRoute.Code(.product("4006381333931"), area: 0.05)]
        var flow = PhotoLogFlow(route: PhotoRoute.plan(codes: codes, label: Self.label, ai: .ready), labelFor: carried)
        // That package's own code is looked up first; unknown too, its label keeps that code.
        #expect(flow.stage == .lookingUp("4006381333931"))
        #expect(flow.barcode == "4006381333931")
        #expect(flow.moveOn() == .card(.label(Self.label, barcode: "4006381333931")))
    }

    @Test func aLabelPhotoWithoutALabelAsksAgain() {
        let code = "9501101542112"
        let ready = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: nil, ai: .ready), labelFor: code)
        #expect(ready.route.steps == [.labelPhoto(code), .ai, .search])
        #expect(ready.note == PhotoLogFlow.noLabelRead)
        #expect(ready.offersNina)
        #expect(ready.barcode == code)
        // The same barcode alone on it, a QR code that isn't food, Nina off: the ask again, then search.
        let again = PhotoLogFlow(route: PhotoRoute.plan(codes: [PhotoRoute.Code(.product(code), area: 0.05),
                                                                PhotoRoute.Code(.other(host: "example.com"), area: 0.2)],
                                                        label: nil, ai: .off), labelFor: code)
        #expect(again.route.steps == [.labelPhoto(code), .search])
        #expect(!again.offersNina)
        // Without a code to carry, a photo like that goes the usual way.
        #expect(PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: nil, ai: .ready), labelFor: "").stage == .nina)
    }

    @Test func aStillWithBarcodeAndLabelIsUnchanged() {
        let route = PhotoRoute.plan(codes: [PhotoRoute.Code(.product("9501101542112"), area: 0.05)], label: Self.label, ai: .ready)
        #expect(!route.steps.contains(.labelPhoto("9501101542112")))
        let flow = PhotoLogFlow(route: route)
        #expect(flow == PhotoLogFlow(route: route, ignoring: [], labelFor: nil))
        #expect(flow.route == route)
        #expect(flow.note == nil)
    }

    @Test func codesTurnedAwayFromArentOfferedAgainOnAStill() {
        // A link whose card the person left ("Take Another Photo"): the next still goes on to Nina.
        let today = FoodCode.link(.today(day: nil))
        let link = PhotoLogFlow(route: PhotoRoute.plan(codes: [PhotoRoute.Code(today, area: 0.05)], label: nil, ai: .ready),
                                ignoring: [today])
        #expect(link.stage == .nina)
        // A product: its lookup and its label ask go; a label on the photo still keeps its code.
        let product = FoodCode.product("9501101542112")
        let alone = PhotoLogFlow(route: PhotoRoute.plan(codes: [PhotoRoute.Code(product, area: 0.05)], label: nil, ai: .ready),
                                 ignoring: [product])
        #expect(alone.route.steps == [.ai, .search])
        let withLabel = PhotoLogFlow(route: PhotoRoute.plan(codes: [PhotoRoute.Code(product, area: 0.05)], label: Self.label, ai: .ready),
                                     ignoring: [product])
        #expect(withLabel.stage == .card(.label(Self.label, barcode: "9501101542112")))
    }

    @Test func theDemoScreensStartWhereTheySay() {
        #expect(PhotoLogDemo(screen: "photo-link") == .link)
        #expect(PhotoLogDemo(screen: "photo-unknown") == .unknown)
        #expect(PhotoLogDemo.link.flow?.stage == .link(.today(day: nil)))
        #expect(PhotoLogDemo.link.flow?.message == "Opens Today.")
        let unknown = PhotoLogDemo.unknown.flow
        #expect(unknown?.stage == .labelPhoto(PhotoLogDemo.productCode))
        #expect(unknown?.note == PhotoLogDemo.unknownLookupText)
        #expect(unknown?.barcode == PhotoLogDemo.productCode)
        #expect(PhotoLogDemo.code.flow == nil)
    }

    @Test func withoutNinaTheRouteGoesToSearch() {
        let off = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: nil, ai: .off))
        #expect(off.stage == .search)
        let setUp = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: nil, ai: .needsKey))
        #expect(setUp.stage == .setUpAI(.needsKey))
        let ready = PhotoLogFlow(route: PhotoRoute.plan(codes: [], label: nil, ai: .ready))
        #expect(ready.stage == .nina)
        #expect(PhotoLogFlow.lookupNote("No values", next: .ai) == "No values – Nina is looking at the photo.")
        #expect(PhotoLogFlow.lookupNote("No values", next: .search) == "No values")
        // The lookup's own texts end with a full stop: one sentence, no ". –".
        #expect(PhotoLogFlow.lookupNote("Open Food Facts doesn't know 9501101542112 yet.", next: .label(Self.label))
                == "Open Food Facts doesn't know 9501101542112 yet – here's what the label says.")
        #expect(PhotoLogFlow.lookupNote("Open Food Facts doesn't know 9501101542112 yet.", next: .ai)
                == "Open Food Facts doesn't know 9501101542112 yet – Nina is looking at the photo.")
        #expect(PhotoLogFlow.lookupNote("Open Food Facts doesn't know 9501101542112 yet.", next: .search)
                == "Open Food Facts doesn't know 9501101542112 yet.")
    }

    @Test func theTitleSaysWhatIsShown() {
        #expect(PhotoLogFlow.title(for: .camera) == "Photo of a Meal")
        #expect(PhotoLogFlow.title(for: .reading) == PhotoLogFlow.title)
        #expect(PhotoLogFlow.title(for: .nina) == PhotoLogFlow.title)
        #expect(PhotoLogFlow.title(for: .search) == PhotoLogFlow.title)
        #expect(PhotoLogFlow.title(for: .lookingUp("9501101542112")) == "Barcode")
        #expect(PhotoLogFlow.title(for: .labelPhoto("9501101542112")) == "Barcode")
        #expect(PhotoLogFlow.title(for: .link(.today(day: nil))) == PhotoLogFlow.title)
        let product = PhotoFoodCard.product(FoodDraft(name: "Test oat drink", unit: .milliliter,
                                                      nutrients: NutrientValues([.energy: 59, .carbs: 6.6])))
        #expect(PhotoLogFlow.title(for: .card(product)) == "Barcode")
        #expect(PhotoLogFlow.title(for: .card(PhotoFoodCard.label(Self.label))) == "Nutrition Label")
    }

    // MARK: Temp files

    @Test func tempFilesGoUnlessAJobStillNeedsThem() throws {
        let running = try #require(UUID(uuidString: "00000000-0000-0000-0000-0000000000A1"))
        let waiting = try #require(UUID(uuidString: "00000000-0000-0000-0000-0000000000A2"))
        let done = try #require(UUID(uuidString: "00000000-0000-0000-0000-0000000000A3"))
        #expect(PhotoLogTemp.fileName(running) == "00000000-0000-0000-0000-0000000000A1.jpg")
        #expect(PhotoLogTemp.id(fromFileName: PhotoLogTemp.fileName(waiting)) == waiting)
        #expect(PhotoLogTemp.id(fromFileName: "notes.txt") == nil)
        #expect(PhotoLogTemp.id(fromFileName: "nope.jpg") == nil)
        let files: [(name: String, modified: Date)] = [
            (PhotoLogTemp.fileName(running), start),
            (PhotoLogTemp.fileName(waiting), start.addingTimeInterval(-3600)),
            (PhotoLogTemp.fileName(done), start),
            ("stray.jpg", start),
        ]
        let stale = PhotoLogTemp.stale(files, keeping: [running, waiting], now: start)
        #expect(stale == [PhotoLogTemp.fileName(done), "stray.jpg"])
        // A day later even a waiting review's photo goes (the review itself has gone by then).
        let later = PhotoLogTemp.stale(files, keeping: [running, waiting], now: start.addingTimeInterval(LogReview.keptFor))
        #expect(later.contains(PhotoLogTemp.fileName(waiting)))
        #expect(PhotoLogTemp.thumbnailLongEdge < PhotoLogTemp.visionLongEdge)
        #expect(AIPhotoPrep.maxLongEdge <= PhotoLogTemp.visionLongEdge)
    }

    @Test func theWordsStayKind() {
        let texts = [PhotoLogFlow.takePhotoInstead, PhotoLogFlow.choosePhotoInstead, PhotoLogFlow.cameraHint,
                     PhotoLogFlow.pickerHint, PhotoLogFlow.slowText, PhotoLogFlow.unreadablePhoto, PhotoLogFlow.photoTooLarge,
                     PhotoLogFlow.reviewReady, PhotoLogFlow.requestText, NutriScore.about, PhotoLogFlow.labelPhotoTitle,
                     PhotoLogFlow.labelChooseTitle, PhotoLogFlow.labelHint, PhotoLogFlow.labelPickerHint, PhotoLogFlow.noLabelRead,
                     PhotoRoute.headline(.labelPhoto("9501101542112")), PhotoRoute.detail(.labelPhoto("9501101542112")) ?? ""]
        for text in texts {
            #expect(!text.isEmpty)
            let lower = text.lowercased()
            for word in ["claude", "opus", "sonnet", "haiku", "cheat", "guilt", "junk", "bad food"] {
                #expect(!lower.contains(word), "\(word) in \(text)")
            }
        }
        #expect(PhotoLogFlow.takePhotoInstead == "Not right? Take a photo instead")
    }
}
