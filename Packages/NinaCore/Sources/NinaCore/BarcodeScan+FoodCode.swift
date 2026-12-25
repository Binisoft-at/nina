import Foundation

// Round 10 (photo logging): what a code the food camera sees is for. A product's barcode (EAN-13,
// EAN-8, UPC-A, UPC-E, ITF-14) or a QR / Data Matrix code that names a product (a GS1 Digital Link
// "https://…/01/<GTIN>", a GS1 element string "(01)<GTIN>…", or just the GTIN's digits) is looked
// up like a scanned barcode – no AI needed. A nina:// link that only shows something
// (`FoodCode.cameraHosts`) shows a small card first and opens only with a tap on its Open; a link
// that would change data or start the microphone never opens from a camera (it is only named).
// Anything else isn't for food ("This code isn't for food"). Pure: the camera
// (App/Sources/Add/BarcodeCamera.swift) reports the payload and the kind of code.

/// What a code in the camera's picture is for.
public enum FoodCode: Equatable, Hashable, Sendable {
    /// A product: the code to look up (own foods with that barcode, then Open Food Facts) –
    /// `BarcodeScan.variants` gives its other forms.
    case product(String)
    /// A nina:// link that only shows something (Today, Log Food, a food's page, the camera…):
    /// its card first ("A Nina link", `NinaLink.inWords`), opened only with a tap on Open.
    case link(NinaLink)
    /// A nina:// link the camera doesn't open: it would change data at once (water, a weigh-in, a
    /// daily check, a saved meal) or start the microphone.
    case closedLink(NinaLink)
    /// A book's or a magazine's barcode (ISBN 978/979, ISSN 977).
    case book
    /// Anything else: a web address (`host`, "example.com"), text, a Wi-Fi code (nil).
    case other(host: String?)

    /// The kind of code the camera read.
    public enum Symbology: String, Sendable {
        /// A product's barcode: EAN-13, EAN-8, UPC-A, UPC-E, ITF-14 (and GS1-128 / Code 128).
        case linear
        case qr
        case dataMatrix
        /// Any other two-dimensional code (Aztec, PDF417).
        case other
    }

    /// The nina:// hosts a code may open from the camera – after a tap on its card's Open: pages
    /// and sheets that only show something – what the owner would tap anyway. Every other route (✎ in docs/SIRI.md: water,
    /// weigh, daytype, check, savedmeal; and call, import) is closed, and so is any route added
    /// later until it is listed here.
    public static let cameraHosts: Set<String> = [
        "today", "add", "log", "quick", "scan", "photo", "score", "foods", "search", "progress", "ask",
        "measure", "checkin", "plan", "review", "settings",
    ]

    /// Whether a link may open from the camera, with a tap on its card (`cameraHosts`).
    public static func opensFromCamera(_ link: NinaLink) -> Bool {
        cameraHosts.contains(link.host)
    }

    // MARK: Reading a code

    /// What `payload` is for. Linear codes count as products when they are a product's digits;
    /// two-dimensional codes are read as a nina:// link, a GS1 Digital Link, a GS1 element string or
    /// a GTIN (its check digit must fit) – else they are `.other`.
    public static func read(_ payload: String, symbology: Symbology, scheme: String = NinaLink.scheme) -> FoodCode {
        let text = payload.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        guard !text.isEmpty else { return .other(host: nil) }
        if symbology == .linear {
            if let code = BarcodeScan.productCode(text) { return productOrBook(code) }
            if let gtin = BarcodeScan.gtin(elementString: text) { return productOrBook(gtin) }
            return .other(host: nil)
        }
        if let url = URL(string: text), let urlScheme = url.scheme?.lowercased() {
            if urlScheme == scheme.lowercased() {
                guard let link = NinaLink.parse(lowercasedScheme(url, scheme: scheme), scheme: scheme) else {
                    return .other(host: nil)
                }
                return opensFromCamera(link) ? .link(link) : .closedLink(link)
            }
            if urlScheme == "http" || urlScheme == "https" {
                if let gtin = BarcodeScan.gtin(digitalLink: url) { return productOrBook(gtin) }
                return .other(host: url.host?.lowercased())
            }
        }
        if let gtin = BarcodeScan.gtin(elementString: text) { return productOrBook(gtin) }
        if text.allSatisfy({ $0.isASCII && $0.isNumber }), BarcodeScan.isGTIN(text) { return productOrBook(text) }
        return .other(host: nil)
    }

    /// A product's code, or `.book` for a book's or magazine's (978, 979, 977 – also as GTIN-14).
    static func productOrBook(_ code: String) -> FoodCode {
        let lookup = BarcodeScan.lookupCode(code)
        if lookup.count == 13, ["977", "978", "979"].contains(String(lookup.prefix(3))) { return .book }
        return .product(lookup)
    }

    /// The link with its scheme and host in lower case ("NINA://ADD", "nina://Today" from a QR
    /// code's capital letters).
    private static func lowercasedScheme(_ url: URL, scheme: String) -> URL {
        guard url.scheme != scheme || url.host != url.host?.lowercased(),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.scheme = scheme
        components.host = components.host?.lowercased()
        return components.url ?? url
    }

    // MARK: Words for the camera

    /// The camera's line while the code is in view: "Barcode – no AI needed", "A Nina link",
    /// "This code isn't for food".
    public var liveHint: String {
        switch self {
        case .product: "Barcode – no AI needed"
        case .link: "A Nina link"
        case .closedLink: "Nina doesn't open this link from the camera"
        case .book: "That's a book's barcode, not food"
        case .other: "This code isn't for food"
        }
    }

    /// One more line for a code that isn't food: "It links to example.com." (nil when there is
    /// nothing to add).
    public var detail: String? {
        switch self {
        case .other(let host?): "It links to \(host)."
        case .closedLink: "Links that change your diary or start the microphone only open when you tap them."
        default: nil
        }
    }

    /// A product's code, nil for anything else.
    public var productCode: String? {
        if case .product(let code) = self { return code }
        return nil
    }

    /// How much the camera prefers a code when it sees several: a product, then a link Nina
    /// opens, then the rest.
    public var rank: Int {
        switch self {
        case .product: 3
        case .link: 2
        case .closedLink, .book: 1
        case .other: 0
        }
    }

    /// The code to act on among several in one picture (the highest `rank`, the first of equals).
    public static func best(_ codes: [FoodCode]) -> FoodCode? {
        codes.enumerated().max { lhs, rhs in
            lhs.element.rank != rhs.element.rank ? lhs.element.rank < rhs.element.rank : lhs.offset > rhs.offset
        }?.element
    }
}

// MARK: - GTINs

extension BarcodeScan {
    /// Digits with a GS1 check digit that fits (GTIN-8, -12, -13 or -14).
    public static func isGTIN(_ digits: String) -> Bool {
        let values = digits.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard values.count == digits.count, [8, 12, 13, 14].contains(values.count) else { return false }
        return checkDigit(Array(values.dropLast())) == values[values.count - 1]
    }

    /// The form a GTIN is looked up by: a GTIN-14 loses the zeros a shorter code was padded with
    /// ("00000096385074" → "96385074", "00012345678905" → "012345678905", "09001234567890" →
    /// "9001234567890"); every other code stays as it is.
    public static func lookupCode(_ digits: String) -> String {
        guard digits.count == 14, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return digits }
        if digits.hasPrefix("000000") { return String(digits.suffix(8)) }
        if digits.hasPrefix("00") { return String(digits.suffix(12)) }
        if digits.hasPrefix("0") { return String(digits.suffix(13)) }
        return digits
    }

    /// The GTIN of a GS1 Digital Link ("https://id.gs1.org/01/09506000134352/10/ABC", any domain
    /// and any path before it, "/gtin/" as the long form of "/01/"); nil for any other address or a
    /// GTIN whose check digit doesn't fit.
    public static func gtin(digitalLink url: URL) -> String? {
        let segments = url.path.split(separator: "/").map(String.init)
        for (index, segment) in segments.enumerated() where index + 1 < segments.count {
            let key = segment.lowercased()
            guard key == "01" || key == "gtin" else { continue }
            let value = segments[index + 1]
            if isGTIN(value) { return value }
        }
        return nil
    }

    /// The GTIN of a GS1 element string: "(01)09501101542112(17)…", "0109501101542112172012…",
    /// with a symbology prefix ("]d2", "]Q3", "]C1") or a group separator; nil when the text
    /// doesn't start with application identifier 01 and a GTIN-14 whose check digit fits.
    public static func gtin(elementString text: String) -> String? {
        var rest = Substring(text)
        var marked = false
        for prefix in ["]d2", "]Q3", "]C1", "]e0", "]J1"] where rest.hasPrefix(prefix) {
            rest = rest.dropFirst(prefix.count)
            marked = true
        }
        while let first = rest.first, first == "\u{1D}" || first == " " {
            rest = rest.dropFirst()
            marked = true
        }
        let bracketed = rest.hasPrefix("(01)")
        guard bracketed || rest.hasPrefix("01") else { return nil }
        rest = rest.dropFirst(bracketed ? 4 : 2)
        let digits = String(rest.prefix(14))
        guard digits.count == 14, isGTIN(digits) else { return nil }
        // Unmarked, unbracketed and with nothing after it, "01" + 14 digits is as likely a plain number.
        if !bracketed, !marked, rest.dropFirst(14).isEmpty { return nil }
        return digits
    }
}
