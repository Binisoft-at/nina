import Foundation
import CoreGraphics
import ImageIO
import Vision
import BinisoftKit
import NinaCore

// Round 10, the food camera's still (iPhone, iPad and Mac – a shutter press, a picked photo or an
// image dropped onto Log Food): read on the device, never with AI –
//   1. decoded upright and downscaled for Vision (`PhotoLogTemp.visionLongEdge`);
//   2. Vision finds the codes (`VNDetectBarcodesRequest`) and the text (`VNRecognizeTextRequest`,
//      accurate, German and English) → `PhotoRoute.Code`s and `NutritionLabelText.read(boxes:)`;
//   3. only when the route may send it to Nina: the photo for Nina, downscaled (long edge ≤ 1568 px,
//      `AIPhotoPrep`) and re-encoded as a JPEG without any metadata (no location, no time, no
//      camera – `BodyPhotoImages.jpeg` writes none, `AIPhotoPrep.strippingMetadata` checks), and the
//      review's thumbnail.
// Everything runs off the main actor and hands back plain values. Nothing here is logged but counts.

enum PhotoLogStill {
    /// What the device read in a still.
    struct Reading: Sendable {
        var codes: [PhotoRoute.Code]
        var label: NutritionLabelText.Reading?
        /// The picture's size in pixels, upright.
        var width: Int
        var height: Int
        /// Text boxes Vision found (for the App Log's counts).
        var textBoxes: Int
        /// A small upright JPEG of the picture for the sheet (no metadata).
        var preview: Data? = nil
        /// Vision failed on this picture.
        var failed = false

        /// For the App Log: counts only.
        var logLine: String {
            failed ? "Photo log: the device couldn't read the photo"
                : "Photo log: \(codes.count) code(s), \(textBoxes) text box(es), label \(label == nil ? "no" : "yes")"
        }
    }

    /// The photo as Nina gets it, and its small picture for the review.
    struct Prepared: Sendable {
        var photo: AIPhotoPrep.Photo
        var thumbnail: Data?
    }

    enum Problem: Error {
        case unreadable, tooLarge
    }

    // MARK: Reading on the device

    /// Codes and a nutrition table in `data` (any image ImageIO reads: HEIC, JPEG, PNG); nil when it
    /// isn't a picture.
    static func read(_ data: Data) async -> Reading? {
        await Task.detached(priority: .userInitiated) { readNow(data) }.value
    }

    static func readNow(_ data: Data) -> Reading? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = BodyPhotoImages.downscaled(source, maxPixels: PhotoLogTemp.visionLongEdge) else { return nil }
        let barcodes = VNDetectBarcodesRequest()
        barcodes.symbologies = [.ean13, .ean8, .upce, .itf14, .code128, .qr, .dataMatrix]
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.recognitionLanguages = ["de-DE", "en-US"]
        text.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        // One at a time: text recognition that fails (a language it lacks) keeps the codes found.
        let codesRead = (try? handler.perform([barcodes])) != nil
        let textRead = (try? handler.perform([text])) != nil
        guard codesRead || textRead else {
            return Reading(codes: [], label: nil, width: image.width, height: image.height, textBoxes: 0, preview: preview(image),
                           failed: true)
        }
        let codes: [PhotoRoute.Code] = (barcodes.results ?? []).compactMap { observation in
            guard let payload = observation.payloadStringValue else { return nil }
            let box = observation.boundingBox
            let code = FoodCode.read(payload, symbology: symbology(observation.symbology))
            return PhotoRoute.Code(code, area: max(0, min(1, Double(box.width * box.height))))
        }
        let boxes: [NutritionLabelText.TextBox] = (text.results ?? []).compactMap { observation in
            guard let string = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox
            return .fromBottomLeft(text: string, x: Double(box.minX), y: Double(box.minY), width: Double(box.width),
                                   height: Double(box.height))
        }
        let label = boxes.isEmpty ? nil : NutritionLabelText.read(boxes: boxes)
        return Reading(codes: codes, label: label, width: image.width, height: image.height, textBoxes: boxes.count,
                       preview: preview(image))
    }

    /// The sheet's picture of the still: 640 px on the long edge.
    static func preview(_ image: CGImage) -> Data? {
        let scale = min(1, 640 / Double(max(image.width, image.height, 1)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        return scaled(image, width: width, height: height).flatMap { BodyPhotoImages.jpeg($0, quality: 0.75) }
    }

    static func symbology(_ symbology: VNBarcodeSymbology) -> FoodCode.Symbology {
        switch symbology {
        case .qr: return .qr
        case .dataMatrix: return .dataMatrix
        case .ean13, .ean8, .upce, .itf14, .code128: return .linear
        default: return .other
        }
    }

    // MARK: The photo for Nina

    /// The photo as it goes to Nina: upright, at most `AIPhotoPrep`'s size, a JPEG with no
    /// metadata that fits `AIPhotoPrep.maxBytes` – smaller quality first, then smaller.
    static func prepare(_ data: Data) async -> Result<Prepared, Problem> {
        await Task.detached(priority: .userInitiated) { prepareNow(data) }.value
    }

    static func prepareNow(_ data: Data) -> Result<Prepared, Problem> {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let upright = BodyPhotoImages.downscaled(source, maxPixels: PhotoLogTemp.visionLongEdge) else {
            return .failure(.unreadable)
        }
        var attempt = AIPhotoPrep.firstAttempt(width: upright.width, height: upright.height)
        while true {
            guard let image = scaled(upright, width: attempt.width, height: attempt.height),
                  let encoded = BodyPhotoImages.jpeg(image, quality: attempt.quality),
                  let jpeg = AIPhotoPrep.strippingMetadata(encoded) else { return .failure(.unreadable) }
            switch AIPhotoPrep.next(after: attempt, bytes: jpeg.count) {
            case .send:
                let photo = AIPhotoPrep.Photo(data: jpeg, width: image.width, height: image.height)
                return .success(Prepared(photo: photo, thumbnail: thumbnail(image)))
            case .retry(let next):
                attempt = next
            case .tooLarge:
                return .failure(.tooLarge)
            }
        }
    }

    /// The review's small picture (no metadata).
    static func thumbnail(_ image: CGImage) -> Data? {
        let long = PhotoLogTemp.thumbnailLongEdge
        let scale = min(1, Double(long) / Double(max(image.width, image.height, 1)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let small = scaled(image, width: width, height: height) else { return nil }
        return BodyPhotoImages.jpeg(small, quality: 0.75)
    }

    /// The review's thumbnail from a kept photo (after a relaunch).
    static func thumbnail(ofJPEG data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = BodyPhotoImages.downscaled(source, maxPixels: PhotoLogTemp.thumbnailLongEdge) else { return nil }
        return BodyPhotoImages.jpeg(image, quality: 0.75)
    }

    /// `image` drawn at exactly `width` × `height` (sRGB, no alpha); the image itself when it already is.
    static func scaled(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        if image.width == width, image.height == height { return image }
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}

// MARK: - The job's temp file

/// The photo of a job while Nina reads it and its review waits: `Caches/PhotoLog/<job id>.jpg`,
/// excluded from backups, never synced, deleted on Add, Cancel or expiry (`PhotoLogTemp.stale`).
enum PhotoLogFiles {
    static var folder: URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return caches.appendingPathComponent(PhotoLogTemp.folder, isDirectory: true)
    }

    static func url(_ id: UUID) -> URL? {
        folder?.appendingPathComponent(PhotoLogTemp.fileName(id))
    }

    /// Keeps the photo of job `id` (device only, out of backups). Main actor: it logs.
    @MainActor
    @discardableResult
    static func save(_ data: Data, for id: UUID) -> Bool {
        guard let directory = Self.folder, var file = Self.url(id) else { return false }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: file, options: .atomic)
            #endif
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
            return true
        } catch {
            AppLog.notice("Photo log: the photo couldn't be kept for its review", category: "ai")
            return false
        }
    }

    static func load(_ id: UUID) -> Data? {
        guard let file = Self.url(id) else { return nil }
        return try? Data(contentsOf: file)
    }

    static func remove(_ id: UUID) {
        guard let file = Self.url(id) else { return }
        try? FileManager.default.removeItem(at: file)
    }

    /// Deletes every photo no job needs any more (`keeping`: running requests and waiting reviews).
    @MainActor
    static func sweep(keeping: Set<UUID>) {
        guard let directory = Self.folder,
              let urls = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let files = urls.map { url -> (name: String, modified: Date) in
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            return (url.lastPathComponent, modified)
        }
        let stale = PhotoLogTemp.stale(files, keeping: keeping, now: Date())
        for name in stale {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
        if !stale.isEmpty { AppLog.info("Photo log: \(stale.count) old photo file(s) removed", category: "ai") }
    }
}
