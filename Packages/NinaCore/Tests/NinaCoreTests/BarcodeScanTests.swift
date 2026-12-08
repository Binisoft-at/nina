import Testing
@testable import NinaCore

@Suite("Barcode camera")
struct BarcodeScanTests {
    @Test func productCodesAreDigitsOnly() {
        #expect(BarcodeScan.productCode("9001234567890") == "9001234567890")
        #expect(BarcodeScan.productCode(" 96385074 ") == "96385074")
        #expect(BarcodeScan.productCode("12345") == nil)
        #expect(BarcodeScan.productCode("123456789012345") == nil)
        #expect(BarcodeScan.productCode("ABC-12345678") == nil)
        #expect(BarcodeScan.productCode("https://example.com") == nil)
        #expect(BarcodeScan.productCode("") == nil)
        #expect(BarcodeScan.productCode(nil) == nil)
        // Other scripts' digits aren't barcode digits.
        #expect(BarcodeScan.productCode("١٢٣٤٥٦٧٨") == nil)
    }

    @Test func upcAIsTheSameProductAsItsEAN13() {
        #expect(BarcodeScan.variants("012345678905") == ["012345678905", "0012345678905"])
        #expect(BarcodeScan.variants("0012345678905") == ["0012345678905", "012345678905"])
        #expect(BarcodeScan.variants("9001234567890") == ["9001234567890"])
        #expect(BarcodeScan.variants("96385074") == ["96385074"])
        #expect(BarcodeScan.variants("04252614") == ["04252614", "042100005264", "0042100005264"])
    }

    @Test func upcEOpensToItsLongForm() {
        // Each last-digit rule once.
        #expect(BarcodeScan.upcA(fromUPCE: "04252614") == "042100005264")
        #expect(BarcodeScan.upcA(fromUPCE: "01234133") == "012300000413")
        #expect(BarcodeScan.upcA(fromUPCE: "01234543") == "012340000053")
        #expect(BarcodeScan.upcA(fromUPCE: "01234558") == "012345000058")
        #expect(BarcodeScan.upcA(fromUPCE: "01234505") == "012000003455")
        // A wrong check digit or another number system: an EAN-8, left as it is.
        #expect(BarcodeScan.upcA(fromUPCE: "04252615") == nil)
        #expect(BarcodeScan.upcA(fromUPCE: "96385074") == nil)
        #expect(BarcodeScan.upcA(fromUPCE: "0425261") == nil)
        // The long forms' check digits are right.
        #expect(BarcodeScan.checkDigit([0, 4, 2, 1, 0, 0, 0, 0, 5, 2, 6]) == 4)
        #expect(BarcodeScan.checkDigit([4, 0, 0, 6, 3, 8, 1, 3, 3, 3, 9, 3]) == 1)
    }

    @Test func zoomOnlyWhenTheCameraCantFocusCloseEnough() {
        // A camera that focuses 20 cm away (a Pro iPhone's main camera) with a 70° picture zooms in.
        let far = BarcodeScan.zoomFactor(minimumFocusDistance: 200, fieldOfView: 70, maxZoom: 10)
        #expect(far > 1.5 && far <= 3)
        // One that focuses at 6 cm doesn't.
        #expect(BarcodeScan.zoomFactor(minimumFocusDistance: 60, fieldOfView: 70, maxZoom: 10) == 1)
        // Unknown distance, odd values and a camera without zoom.
        #expect(BarcodeScan.zoomFactor(minimumFocusDistance: -1, fieldOfView: 70, maxZoom: 10) == 1)
        #expect(BarcodeScan.zoomFactor(minimumFocusDistance: 200, fieldOfView: 0, maxZoom: 10) == 1)
        #expect(BarcodeScan.zoomFactor(minimumFocusDistance: .nan, fieldOfView: 70, maxZoom: 10) == 1)
        #expect(BarcodeScan.zoomFactor(minimumFocusDistance: 200, fieldOfView: 70, maxZoom: 1) == 1)
        #expect(BarcodeScan.zoomFactor(minimumFocusDistance: 2000, fieldOfView: 70, maxZoom: 10) == 3)
    }
}
