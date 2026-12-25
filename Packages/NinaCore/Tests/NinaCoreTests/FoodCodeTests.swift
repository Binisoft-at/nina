import Foundation
import Testing
@testable import NinaCore

/// Round 10: what a code in the food camera's picture is for – a product (barcode, GS1 Digital
/// Link, element string, a GTIN in a QR code), a nina:// link (opened only when it just shows
/// something), a book, or anything else. All codes are examples or made up (check digits fit).
@Suite("Food codes")
struct FoodCodeTests {
    func read(_ text: String, _ symbology: FoodCode.Symbology = .qr) -> FoodCode {
        FoodCode.read(text, symbology: symbology)
    }

    // MARK: Barcodes

    @Test func productBarcodesAreLookedUp() {
        #expect(read("9001234567896", .linear) == .product("9001234567896"))
        #expect(read(" 96385074\n", .linear) == .product("96385074"))
        #expect(read("012345678905", .linear) == .product("012345678905"))
        // ITF-14 with a padded GTIN-13: looked up by the 13 digits.
        #expect(read("09501101542112", .linear) == .product("9501101542112"))
        // GS1-128 (Code 128) carrying application identifier 01.
        #expect(read("]C10109501101542112", .linear) == .product("9501101542112"))
        // Not a product's code.
        #expect(read("ABC-1234", .linear) == .other(host: nil))
        #expect(read("12345", .linear) == .other(host: nil))
        #expect(read("", .linear) == .other(host: nil))
    }

    @Test func booksAreNotFood() {
        #expect(read("9783161484100", .linear) == .book)
        #expect(read("9791234567896", .linear) == .book)
        #expect(read("09783161484100", .linear) == .book)
        #expect(FoodCode.book.liveHint == "That's a book's barcode, not food")
    }

    @Test func gtinsInAQRCode() {
        #expect(read("9501101542112") == .product("9501101542112"))
        #expect(read("96385074", .dataMatrix) == .product("96385074"))
        // A check digit that doesn't fit is just a number.
        #expect(read("9501101542113") == .other(host: nil))
        #expect(read("123456") == .other(host: nil))
    }

    @Test func checkDigitsAndLookupForms() {
        for code in ["9501101542112", "09501101542112", "96385074", "012345678905", "00000096385074"] {
            #expect(BarcodeScan.isGTIN(code), "\(code)")
        }
        #expect(!BarcodeScan.isGTIN("9501101542113"))
        #expect(!BarcodeScan.isGTIN("950110154211"))
        #expect(!BarcodeScan.isGTIN("95011015300a3"))
        #expect(BarcodeScan.lookupCode("00000096385074") == "96385074")
        #expect(BarcodeScan.lookupCode("00012345678905") == "012345678905")
        #expect(BarcodeScan.lookupCode("09501101542112") == "9501101542112")
        #expect(BarcodeScan.lookupCode("19501101542119") == "19501101542119")
        #expect(BarcodeScan.lookupCode("9501101542112") == "9501101542112")
        // A UPC-A found in a Digital Link is looked up in both its forms.
        #expect(BarcodeScan.variants(BarcodeScan.lookupCode("00012345678905")) == ["012345678905", "0012345678905"])
    }

    // MARK: GS1 Digital Link and element strings

    @Test func digitalLinksNameTheirProduct() {
        #expect(read("https://id.gs1.org/01/09506000134352") == .product("9506000134352"))
        #expect(read("https://id.gs1.org/01/09506000134352/10/ABC123?17=271231") == .product("9506000134352"))
        // Any domain, a path before it, the long form "gtin", capital letters (QR alphanumeric mode).
        #expect(read("https://brand.example/products/gtin/09506000134352/ser/42") == .product("9506000134352"))
        #expect(read("HTTPS://ID.GS1.ORG/01/09506000134352") == .product("9506000134352"))
        #expect(read("https://example.com/01/9501101542112") == .product("9501101542112"))
        #expect(read("http://example.com/01/96385074") == .product("96385074"))
        // A wrong check digit or no GTIN after "01": just a web address.
        #expect(read("https://id.gs1.org/01/09506000134353") == .other(host: "id.gs1.org"))
        #expect(read("https://example.com/menu/01") == .other(host: "example.com"))
        #expect(read("https://www.Example.com/recipe?id=01") == .other(host: "www.example.com"))
    }

    @Test func elementStrings() {
        #expect(read("(01)09501101542112(17)271231(10)AB12") == .product("9501101542112"))
        #expect(read("]d20109501101542112172712311" + "0AB12", .dataMatrix) == .product("9501101542112"))
        #expect(read("01095011015421121727123110AB12\u{1D}21XYZ", .dataMatrix) == .product("9501101542112"))
        #expect(read("]Q3(01)09506000134352") == .product("9506000134352"))
        // "01" and 14 digits with nothing after: as likely a plain number.
        #expect(BarcodeScan.gtin(elementString: "0109501101542112") == nil)
        #expect(BarcodeScan.gtin(elementString: "(01)09501101542113") == nil)
        #expect(BarcodeScan.gtin(elementString: "(02)09501101542112") == nil)
    }

    // MARK: nina:// links

    @Test func ninaLinksThatOnlyShowSomethingOpenWithATap() {
        #expect(read("nina://today") == .link(.today(day: nil)))
        #expect(read("nina://add?meal=lunch&text=2%20eggs") == .link(.add(meal: "lunch", day: nil, text: "2 eggs")))
        #expect(read("nina://log?item=usda%3A09040") == .link(.log(item: "usda:09040", meal: nil)))
        #expect(read("nina://photo?meal=dinner") == .link(.photo(meal: "dinner", day: nil)))
        #expect(read("NINA://SCAN") == .link(.scan))
        // Capital letters in the host alone (a QR code's alphanumeric mode, a hand-made code).
        #expect(read("nina://Today") == .link(.today(day: nil)))
        #expect(read("Nina://PROGRESS") == .link(.progress))
        #expect(read("nina://WATER?ml=500") == .closedLink(.water(ml: "500")))
        #expect(read("nina://ask?text=Hi") == .link(.ask(text: "Hi")))
        #expect(read("nina://progress") == .link(.progress))
    }

    @Test func linksThatChangeDataNeverOpenFromTheCamera() {
        #expect(read("nina://water?ml=500") == .closedLink(.water(ml: "500")))
        #expect(read("nina://weigh?value=74.2") == .closedLink(.weigh(value: "74.2", check: false)))
        #expect(read("nina://check/creatine") == .closedLink(.check(id: "creatine", state: .done)))
        #expect(read("nina://daytype/gym") == .closedLink(.dayType(id: "gym")))
        #expect(read("nina://savedmeal?id=6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B")
                == .closedLink(.savedMeal(id: "6A1E2F7B-7A2C-4D0B-9C1D-2B9C3E4F5A6B", meal: nil)))
        #expect(read("nina://import") == .closedLink(.importCSV))
        // The call never starts from a code, and a route added later stays closed until listed.
        #expect(!FoodCode.cameraHosts.contains("call"))
        #expect(FoodCode.cameraHosts.contains("score"))
        #expect(!FoodCode.cameraHosts.contains("water"))
        // A host Nina doesn't know isn't a link at all.
        #expect(read("nina://unknown") == .other(host: nil))
        #expect(FoodCode.closedLink(.water(ml: nil)).detail?.contains("only open when you tap them") == true)
    }

    @Test func everyLinkIsOpenOrClosed() {
        let links: [NinaLink] = [
            .today(day: nil), .add(meal: nil, day: nil, text: nil), .log(item: "usda:1", meal: nil), .quick, .scan,
            .photo(meal: nil, day: nil), .water(ml: nil), .weigh(value: nil, check: false), .measure(mode: nil), .checkIn,
            .dayType(id: nil), .check(id: "x", state: .done), .importCSV, .plan, .progress, .review(phase: nil), .foods,
            .settings, .search, .savedMeal(id: "x", meal: nil), .ask(text: nil),
        ]
        let closed = links.filter { !FoodCode.opensFromCamera($0) }.map(\.host)
        #expect(closed == ["water", "weigh", "daytype", "check", "import", "savedmeal"])
    }

    // MARK: Everything else

    @Test func otherCodesAreNotFood() {
        #expect(read("https://example.com/menu") == .other(host: "example.com"))
        #expect(read("WIFI:S:Cafe;T:WPA;P:secret;;") == .other(host: nil))
        #expect(read("Hello there") == .other(host: nil))
        #expect(read("mailto:someone@example.com") == .other(host: nil))
        #expect(FoodCode.other(host: "example.com").liveHint == "This code isn't for food")
        #expect(FoodCode.other(host: "example.com").detail == "It links to example.com.")
        #expect(FoodCode.other(host: nil).detail == nil)
        #expect(FoodCode.product("96385074").liveHint == "Barcode – no AI needed")
    }

    @Test func theBestOfSeveralCodes() {
        let marketing = FoodCode.other(host: "example.com")
        let product = FoodCode.product("9501101542112")
        let link = FoodCode.link(.today(day: nil))
        #expect(FoodCode.best([marketing, product, link]) == product)
        #expect(FoodCode.best([marketing, link]) == link)
        #expect(FoodCode.best([marketing, .book]) == .book)
        #expect(FoodCode.best([.product("96385074"), product]) == .product("96385074"))
        #expect(FoodCode.best([]) == nil)
        #expect(product.productCode == "9501101542112")
        #expect(link.productCode == nil)
    }
}
