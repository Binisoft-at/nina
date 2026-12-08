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
