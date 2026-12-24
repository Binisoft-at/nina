import Foundation

// Round 10 (photo logging): how a meal photo is made ready before it goes to Nina. The app draws
// the photo upright into a new picture of `size(width:height:)` (at most 1568 px on the long edge
// and about 1.2 megapixels – what the model reads at full detail, so more only costs time), encodes
// it as JPEG at `qualities` until it fits `maxBytes`, smaller still when it doesn't, and passes the
// bytes through `strippingMetadata` – so no location, time, device or other photo data leaves the
// phone. Pure byte and size rules, tested on Linux; the drawing and encoding are the app's.

/// Getting a meal photo ready to send.
public enum AIPhotoPrep {
    /// The long edge at most.
    public static let maxLongEdge = 1568
    /// Pixels at most (about 1,600 image tokens).
    public static let maxPixels = 1_200_000
    /// The JPEG at most (base64 makes it a third larger on the way).
    public static let maxBytes = 1_500_000
    /// Tried in turn until the JPEG fits.
    public static let qualities: [Double] = [0.8, 0.7, 0.6, 0.5]
    /// When even the lowest quality is too large, the picture shrinks by this much and starts again.
    public static let shrink = 0.8
    /// Smaller than this the photo is too small to judge a plate: it is sent as it is.
    public static let minLongEdge = 512
    public static let mediaType = "image/jpeg"

    /// A photo ready to send.
    public struct Photo: Equatable, Sendable {
        public var data: Data
        public var width: Int
        public var height: Int
        public var mediaType: String

        public init(data: Data, width: Int, height: Int, mediaType: String = AIPhotoPrep.mediaType) {
            self.data = data
            self.width = width
            self.height = height
            self.mediaType = mediaType
        }

        public var base64: String { data.base64EncodedString() }
    }

    // MARK: Size

    /// The size to draw a `width` × `height` photo at: the aspect kept, never larger than the
    /// photo, the long edge at most `maxLongEdge` and at most `maxPixels` in all.
    public static func size(width: Int, height: Int) -> (width: Int, height: Int) {
        guard width > 0, height > 0 else { return (0, 0) }
        let w = Double(width), h = Double(height)
        var scale = min(1, Double(maxLongEdge) / max(w, h))
        if w * h * scale * scale > Double(maxPixels) { scale = (Double(maxPixels) / (w * h)).squareRoot() }
        return (max(1, Int((w * scale).rounded(.down))), max(1, Int((h * scale).rounded(.down))))
    }

    // MARK: Encoding until it fits

    /// One try at encoding: the size and the JPEG quality.
    public struct Attempt: Equatable, Sendable {
        public var width: Int
        public var height: Int
        public var quality: Double

        public init(width: Int, height: Int, quality: Double) {
            self.width = width
            self.height = height
            self.quality = quality
        }
    }

    /// What to do after a try.
    public enum Next: Equatable, Sendable {
        /// The JPEG fits: send it.
        case send
        /// Encode again like this.
        case retry(Attempt)
        /// Even small and at the lowest quality it doesn't fit (an unusual picture): don't send.
        case tooLarge
    }

    /// The first try for a photo of `width` × `height`.
    public static func firstAttempt(width: Int, height: Int) -> Attempt {
        let size = size(width: width, height: height)
        return Attempt(width: size.width, height: size.height, quality: qualities[0])
    }

    /// After a try gave `bytes`: send, the next quality, or – past the lowest – 80 % of the size at
    /// the first quality again; too large once the long edge would go under `minLongEdge`.
    public static func next(after attempt: Attempt, bytes: Int) -> Next {
        if bytes <= maxBytes { return .send }
        if let index = qualities.firstIndex(of: attempt.quality), index + 1 < qualities.count {
            return .retry(Attempt(width: attempt.width, height: attempt.height, quality: qualities[index + 1]))
        }
        let width = Int((Double(attempt.width) * shrink).rounded(.down))
        let height = Int((Double(attempt.height) * shrink).rounded(.down))
        guard max(width, height) >= minLongEdge, min(width, height) >= 1 else { return .tooLarge }
        return .retry(Attempt(width: width, height: height, quality: qualities[0]))
    }

    // MARK: No metadata

    /// The JPEG without anything but the picture: Exif and XMP (APP1: location, time, camera),
    /// the other application segments, comments, an MPF index (APP2), thumbnails (JFIF's and
    /// JFXX) and whatever follows the end of the image (a second picture, a depth or gain map) are
    /// left out; JFIF's header (APP0), the colour profile (APP2 ICC_PROFILE) and Adobe's colour
    /// note (APP14) stay, so the colours look right.
    /// Nil when the data isn't a JPEG this can read.
    public static func strippingMetadata(_ jpeg: Data) -> Data? {
        let bytes = [UInt8](jpeg)
        guard bytes.count >= 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var out: [UInt8] = [0xFF, 0xD8]
        out.reserveCapacity(bytes.count)
        var index = 2
        while index < bytes.count {
            guard bytes[index] == 0xFF else { return nil }
            // Fill bytes before a marker.
            var markerIndex = index + 1
            while markerIndex < bytes.count, bytes[markerIndex] == 0xFF { markerIndex += 1 }
            guard markerIndex < bytes.count else { return nil }
            let marker = bytes[markerIndex]
            index = markerIndex + 1
            if marker == 0xD9 {
                out += [0xFF, 0xD9]
                return Data(out)
            }
            if (0xD0...0xD7).contains(marker) || marker == 0x01 {
                out += [0xFF, marker]
                continue
            }
            guard index + 1 < bytes.count else { return nil }
            let length = Int(bytes[index]) << 8 | Int(bytes[index + 1])
            guard length >= 2, index + length <= bytes.count else { return nil }
            let payload = bytes[(index + 2)..<(index + length)]
            if marker == 0xE0, starts(payload, with: "JFIF\0"), payload.count > jfifLength {
                // JFIF with a thumbnail: the header only (no thumbnail – it can show more than the picture).
                out += [0xFF, 0xE0, 0, UInt8(jfifLength + 2)]
                out += payload.prefix(jfifLength - 2) + [0, 0]
            } else if keeps(marker, payload: payload) {
                out += [0xFF, marker]
                out += bytes[index..<(index + length)]
            }
            index += length
            if marker == 0xDA {
                // The scan's data runs to the next marker (0xFF 0x00 is a data byte, 0xFF 0xD0–D7 a restart).
                var end = index
                while end + 1 < bytes.count {
                    if bytes[end] == 0xFF, bytes[end + 1] != 0x00, !(0xD0...0xD7).contains(bytes[end + 1]) { break }
                    end += 1
                }
                if end + 1 >= bytes.count { end = bytes.count }
                out += bytes[index..<end]
                index = end
            }
        }
        return Data(out)
    }

    /// Whether a JPEG still carries metadata `strippingMetadata` would take out (for the test and
    /// a check before sending).
    public static func hasMetadata(_ jpeg: Data) -> Bool {
        guard let stripped = strippingMetadata(jpeg) else { return false }
        return stripped != jpeg
    }

    /// A JFIF header without a thumbnail: "JFIF\0", version, units, densities, thumbnail size 0 × 0.
    static let jfifLength = 14

    /// Segments that stay: everything that isn't an application segment or a comment, plus JFIF,
    /// the ICC profile and Adobe's. JFIF's extension (JFXX) holds only a thumbnail: it goes.
    static func keeps(_ marker: UInt8, payload: ArraySlice<UInt8>) -> Bool {
        switch marker {
        case 0xE0: return starts(payload, with: "JFIF\0")
        case 0xE2: return starts(payload, with: "ICC_PROFILE")
        case 0xEE: return starts(payload, with: "Adobe")
        case 0xE1, 0xE3...0xED, 0xEF, 0xFE: return false
        default: return true
        }
    }

    private static func starts(_ payload: ArraySlice<UInt8>, with text: String) -> Bool {
        let prefix = Array(text.utf8)
        return payload.count >= prefix.count && Array(payload.prefix(prefix.count)) == prefix
    }
}
