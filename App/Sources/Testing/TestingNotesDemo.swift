import Foundation
import CoreGraphics
import CoreText
import ImageIO
import NinaCore

/// Made-up testing notes for the demo and the screenshots (`-DemoScreen testing-notes`,
/// `testing-note`, `testing-button`): three waiting notes – one with a drawn "screenshot", one with
/// a drawn label photo – and one sent yesterday. Drawn placeholders labelled "SAMPLE", never a real
/// screen or photo.
enum TestingNotesDemo {
    static func seed(into files: URL) -> TestingNotebook {
        let now = Date()
        var book = TestingNotebook()
        let screen = save(drawnScreen(), kind: .screen, ext: "png", into: files)
        let label = save(AIPackageDemo.label(), kind: .image, ext: "jpg", into: files)
        book.save(TestingNote(created: now.addingTimeInterval(-50 * 60),
                              text: "The breakfast row is cut off when the text is large – the kcal run into the plus.",
                              attachments: [screen].compactMap { $0 },
                              context: context(screen: "Today tab", textSize: "Accessibility L")), now: now)
        book.save(TestingNote(created: now.addingTimeInterval(-32 * 60),
                              text: "Ask Nina should know my training days without me saying them every time.",
                              context: context(screen: "Today tab · sheet: aiChat")), now: now)
        book.save(TestingNote(created: now.addingTimeInterval(-9 * 60),
                              text: "Scanning this pudding took a few seconds, then it worked.",
                              attachments: [label].compactMap { $0 },
                              context: context(screen: "Today tab · sheet: scanBarcode")), now: now)
        let sent = TestingNote(created: now.addingTimeInterval(-26 * 3_600),
                               text: "Variety in the score is easy to understand.",
                               context: context(screen: "Progress tab (nutrition) · sheet: nutritionScore"))
        book.save(sent, now: now)
        book.markSent([sent.id], at: now.addingTimeInterval(-25 * 3_600))
        return book
    }

    /// The editor's demo: a new note half written, with a drawn screen.
    static func draft() -> TestingDraft {
        let png = drawnScreen().flatMap { encoded($0, ext: "png") }
        let note = TestingNote(created: Date(), text: "The kcal number runs into the plus when the text is large.",
                               context: context(screen: "Today tab", textSize: "Accessibility L"))
        return TestingDraft(note: note, isNew: true, screens: png.map { [$0] } ?? [])
    }

    /// A made-up context like the device's.
    static func context(screen: String, textSize: String = "Large (default)") -> TestingContext {
        TestingContext(screen: screen, day: nil, app: "1.9.0 (88)", device: "iPhone17,1", system: "iOS 26.2",
                       appearance: "Light", textSize: textSize)
    }

    private static func save(_ image: CGImage?, kind: TestingAttachment.Kind, ext: String, into files: URL) -> TestingAttachment? {
        guard let image, let data = encoded(image, ext: ext),
              let thumb = BodyPhotoImages.jpeg(image, quality: 0.7) else { return nil }
        let attachment = TestingAttachment(kind: kind, fileExtension: ext, bytes: data.count)
        do {
            try data.write(to: files.appendingPathComponent(attachment.fileName))
            try thumb.write(to: files.appendingPathComponent(attachment.thumbnailName))
        } catch {
            return nil
        }
        return attachment
    }

    private static func encoded(_ image: CGImage, ext: String) -> Data? {
        if ext == "jpg" { return BodyPhotoImages.jpeg(image, quality: 0.9) }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// A phone screen drawn in grey and green: a title, a card with three rows, the bar at the bottom.
    static func drawnScreen() -> CGImage? {
        let width = 590, height = 1_280
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.96, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        text("Today", size: 54, bold: true, in: context, at: CGPoint(x: 40, y: 1_120))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.addPath(CGPath(roundedRect: CGRect(x: 30, y: 640, width: 530, height: 420), cornerWidth: 36, cornerHeight: 36, transform: nil))
        context.fillPath()
        text("Breakfast", size: 40, bold: true, in: context, at: CGPoint(x: 70, y: 990))
        let rows = ["Avocado toast", "Banana", "Coffee"]
        for (index, row) in rows.enumerated() {
            let y = CGFloat(890 - index * 90)
            text(row, size: 34, bold: false, in: context, at: CGPoint(x: 70, y: y))
            context.setFillColor(CGColor(red: 0.90, green: 0.90, blue: 0.88, alpha: 1))
            context.fill(CGRect(x: 70, y: y - 30, width: 450, height: 2))
        }
        context.setStrokeColor(CGColor(red: 0.07, green: 0.42, blue: 0.30, alpha: 1))
        context.setLineWidth(6)
        context.strokeEllipse(in: CGRect(x: 470, y: 975, width: 56, height: 56))
        context.setFillColor(CGColor(red: 0.07, green: 0.42, blue: 0.30, alpha: 0.12))
        context.addPath(CGPath(roundedRect: CGRect(x: 30, y: 60, width: 530, height: 110), cornerWidth: 55, cornerHeight: 55, transform: nil))
        context.fillPath()
        text("SAMPLE", size: 64, bold: true, in: context, at: CGPoint(x: 170, y: 380))
        return context.makeImage()
    }

    private static func text(_ string: String, size: CGFloat, bold: Bool, in context: CGContext, at point: CGPoint) {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let colour = CGColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 0.9)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes) as CFAttributedString)
        context.textPosition = point
        CTLineDraw(line, context)
    }
}
