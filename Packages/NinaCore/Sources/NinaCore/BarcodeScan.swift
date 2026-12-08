import Foundation

/// The camera's side of a barcode: which codes count as a product's barcode, the forms one product
/// is reported in, and how far the camera zooms so a small code is sharp at its closest focus.
public enum BarcodeScan {
    /// The code when it can be a product's barcode (EAN-8, UPC-E, UPC-A, EAN-13, ITF-14: 6 to 14
    /// digits and nothing else); nil for anything else the camera reads.
    public static func productCode(_ payload: String?) -> String? {
        guard let code = payload?.trimmingCharacters(in: .whitespacesAndNewlines),
              (6...14).contains(code.count),
              code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return code
    }

    /// One product under the forms a scanner reports it in: a UPC-A code as its 12 digits or as an
    /// EAN-13 with a leading 0, and a short UPC-E code also in its long form (Open Food Facts knows
    /// those products by the long one). The code itself comes first.
    public static func variants(_ digits: String) -> [String] {
        if digits.count == 12 { return [digits, "0" + digits] }
        if digits.count == 13, digits.hasPrefix("0") { return [digits, String(digits.dropFirst())] }
        if let long = upcA(fromUPCE: digits) { return [digits, long, "0" + long] }
        return [digits]
    }

    /// The 12-digit UPC-A of an 8-digit UPC-E code ("04252614" → "042100005264"); nil when the code
    /// isn't a UPC-E (another number system, or the check digit doesn't fit – an EAN-8 then).
    public static func upcA(fromUPCE code: String) -> String? {
        let digits = code.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard digits.count == 8, code.count == 8, digits[0] == 0 || digits[0] == 1 else { return nil }
        let x = Array(digits[1...6])
        let body: [Int]
        switch x[5] {
        case 0...2: body = [x[0], x[1], x[5], 0, 0, 0, 0, x[2], x[3], x[4]]
        case 3: body = [x[0], x[1], x[2], 0, 0, 0, 0, 0, x[3], x[4]]
        case 4: body = [x[0], x[1], x[2], x[3], 0, 0, 0, 0, 0, x[4]]
        default: body = [x[0], x[1], x[2], x[3], x[4], 0, 0, 0, 0, x[5]]
        }
        let first11 = [digits[0]] + body
        guard checkDigit(first11) == digits[7] else { return nil }
        return (first11 + [digits[7]]).map(String.init).joined()
    }

    /// The GS1 check digit of the digits before it (UPC-A, EAN-13, EAN-8).
    static func checkDigit(_ digits: [Int]) -> Int {
        // Weights 3 and 1 from the right.
        let sum = digits.reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 3 : 1) }
        return (10 - sum % 10) % 10
    }

    /// How far to zoom so a code `codeSize` mm wide fills `fill` of the picture while it is still
    /// at least the camera's closest focus distance away (Apple's barcode sample): 1 when the camera
    /// focuses close enough or reports no distance, at most `maxZoom` and never above 3.
    /// - Parameters:
    ///   - minimumFocusDistance: the camera's closest focus in mm (-1: unknown).
    ///   - fieldOfView: the picture's horizontal field of view in degrees.
    public static func zoomFactor(minimumFocusDistance: Double, fieldOfView: Double, codeSize: Double = 30,
                                  fill: Double = 0.5, maxZoom: Double) -> Double {
        guard minimumFocusDistance > 0, fieldOfView > 0, fieldOfView < 180, codeSize > 0, fill > 0,
              minimumFocusDistance.isFinite, maxZoom.isFinite else { return 1 }
        let halfAngle = fieldOfView / 2 * .pi / 180
        let subjectDistance = codeSize / fill / tan(halfAngle)
        guard subjectDistance > 0, subjectDistance < minimumFocusDistance else { return 1 }
        return max(1, min(minimumFocusDistance / subjectDistance, maxZoom, 3))
    }
}
