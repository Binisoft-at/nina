import Foundation
import CoreGraphics
import CoreText
import ImageIO
import NinaCore

/// Made-up items for the demo (`-Demo -DemoScreen aipackage`, the screenshots) and the tour's
/// practice page: drawn placeholder images labelled "SAMPLE" – a nutrition label, a bakery roll,
/// a recipe card – and a note, written to a temporary folder, and the request "Plan the next 3
/// days". Never a real photo. `answer(today:)` is a made-up AI answer for the import preview.
enum AIPackageDemo {
    static func seed(into folder: URL) -> [AIPackageItem] {
        let start = Date().addingTimeInterval(-3_600)
        let drawn: [(kind: AIPackageKind, note: String, image: CGImage?)] = [
            (.label, "Protein pudding, I eat one cup most days", label()),
            (.food, "Bakery roll from the corner shop, about 80 g", roll()),
            (.recipe, "Makes 4 portions", recipe()),
        ]
        var items: [AIPackageItem] = []
        for (index, entry) in drawn.enumerated() {
            guard let image = entry.image,
                  let jpeg = BodyPhotoImages.jpeg(image, quality: 0.9),
                  let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
                  let processed = AIPackagePhotos.process(source) else { continue }
            let id = UUID()
            do {
                try processed.image.write(to: folder.appendingPathComponent(AIPackage.photoFile(id)))
                try processed.thumbnail.write(to: folder.appendingPathComponent(AIPackage.thumbnailFile(id)))
            } catch {
                continue
            }
            items.append(AIPackageItem(id: id, kind: entry.kind, note: entry.note, added: start.addingTimeInterval(Double(index) * 60),
                                       hasPhoto: true, bytes: processed.image.count))
        }
        items.append(AIPackageItem(kind: .meal, note: "Every weekday: 50 g rolled oats, 150 g skyr, 1 banana, 10 g chia seeds, 15 g walnuts, cinnamon",
                                   added: start.addingTimeInterval(300), hasPhoto: false))
        return items
    }

    /// The demo's request: "Plan the next 3 days" (the screenshot of the AI Package shows it).
    static var request: AIPackageRequest {
        var request = AIPackageRequest()
        request.choose(.planNextDays)
        return request
    }

    /// A made-up answer of an AI (`-DemoScreen aipackageanswer`): one new food, then diary rows for
    /// today and the two days after – two of today's rows repeat the demo diary's skyr and planned
    /// salmon ("already there"), the rest fill the empty meals, planned.
    static func answer(today: DayKey) -> String {
        let food = [",Protein pudding chocolate,Protein-Pudding Schoko,Muster,dairy,,g,74,10,5.6,1.3,0.6,4.2,0.8,0.2,cup=200,,,estimated"]
        func row(_ offset: Int, _ time: String, _ meal: String, _ name: String, _ amount: String, _ unit: String, _ grams: String,
                 note: String = "") -> String {
            let quoted = name.contains(",") ? "\"\(name)\"" : name
            let day = today.adding(days: offset).rawValue
            return ",\(day),\(time),\(meal),\(quoted),,\(amount),\(unit),\(grams),,,,,,,,,\(note),planned"
        }
        let diary = [
            row(0, "16:00", "Snacks", "Skyr, plain", "1", "pot", "150"),
            row(0, "18:30", "Dinner", "Salmon, baked", "1", "fillet", "154"),
            row(0, "21:00", "Snacks", "Protein pudding chocolate", "1", "cup", "200", note: "for protein"),
            row(1, "07:30", "Breakfast", "Rolled oats", "60", "g", "60"),
            row(1, "07:30", "Breakfast", "Skyr, plain", "150", "g", "150"),
            row(1, "07:30", "Breakfast", "Banana", "1", "piece", "120"),
            row(1, "12:30", "Lunch", "Chicken breast, roasted", "150", "g", "150", note: "for protein"),
            row(1, "12:30", "Lunch", "White rice, cooked", "200", "g", "200"),
            row(1, "16:00", "Snacks", "Apple", "1", "piece", "180"),
            row(1, "18:30", "Dinner", "Salmon, cooked", "150", "g", "150"),
            row(1, "18:30", "Dinner", "Potato, boiled", "250", "g", "250"),
            row(2, "07:30", "Breakfast", "Rolled oats", "60", "g", "60"),
            row(2, "07:30", "Breakfast", "Walnuts", "15", "g", "15"),
            row(2, "12:30", "Lunch", "Chicken breast, roasted", "150", "g", "150"),
            row(2, "12:30", "Lunch", "White rice, cooked", "200", "g", "200"),
            row(2, "16:00", "Snacks", "Protein pudding chocolate", "1", "cup", "200"),
            row(2, "18:30", "Dinner", "Spaghetti with tomato sauce", "350", "g", "350"),
        ]
        return ([FoodCSV.header.joined(separator: ",")] + food).joined(separator: "\n") + "\n\n"
            + ([DiaryCSV.header.joined(separator: ",")] + diary).joined(separator: "\n") + "\n"
    }

    // MARK: Drawings (900 × 1200, origin bottom left)

    static let width = 900
    static let height = 1200

    /// A white nutrition label on a pale package.
    static func label() -> CGImage? {
        canvas(top: (0.93, 0.89, 0.80), bottom: (0.86, 0.80, 0.68)) { context in
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 150, y: 260, width: 600, height: 700))
            context.setStrokeColor(CGColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1))
            context.setLineWidth(4)
            context.stroke(CGRect(x: 150, y: 260, width: 600, height: 700))
            context.setFillColor(CGColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1))
            text("Nutrition per 100 g", size: 40, bold: true, in: context, at: CGPoint(x: 180, y: 880))
            let rows = ["Energy  320 kJ / 76 kcal", "Fat  1.4 g", "  of which saturates  0.9 g", "Carbohydrate  5.8 g",
                        "  of which sugars  4.3 g", "Protein  10 g", "Salt  0.21 g"]
            for (index, row) in rows.enumerated() {
                let y = CGFloat(800 - index * 74)
                context.fill(CGRect(x: 180, y: y + 52, width: 540, height: 2))
                text(row, size: 34, bold: false, in: context, at: CGPoint(x: 180, y: y))
            }
            text("SAMPLE", size: 64, bold: true, in: context, at: CGPoint(x: 300, y: 120))
        }
    }

    /// A bakery roll on a plate.
    static func roll() -> CGImage? {
        canvas(top: (0.84, 0.88, 0.90), bottom: (0.70, 0.74, 0.78)) { context in
            context.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.95, alpha: 1))
            context.fillEllipse(in: CGRect(x: 110, y: 330, width: 680, height: 560))
            context.setFillColor(CGColor(red: 0.72, green: 0.48, blue: 0.24, alpha: 1))
            context.fillEllipse(in: CGRect(x: 250, y: 460, width: 400, height: 300))
            context.setFillColor(CGColor(red: 0.42, green: 0.50, blue: 0.26, alpha: 1))
            for index in 0..<24 {
                let x = 300 + CGFloat((index * 53) % 300)
                let y = 520 + CGFloat((index * 37) % 190)
                context.fillEllipse(in: CGRect(x: x, y: y, width: 18, height: 11))
            }
            text("SAMPLE", size: 64, bold: true, in: context, at: CGPoint(x: 300, y: 140))
        }
    }

    /// A recipe card.
    static func recipe() -> CGImage? {
        canvas(top: (0.96, 0.94, 0.88), bottom: (0.90, 0.87, 0.79)) { context in
            text("Lentil soup", size: 60, bold: true, in: context, at: CGPoint(x: 110, y: 1020))
            text("Serves 4", size: 36, bold: false, in: context, at: CGPoint(x: 110, y: 950))
            let lines = ["250 g red lentils", "1 onion", "2 carrots", "10 g fresh ginger", "1 l vegetable broth", "1 tbsp olive oil",
                         "Simmer for 20 minutes."]
            for (index, line) in lines.enumerated() {
                text("• " + line, size: 38, bold: false, in: context, at: CGPoint(x: 130, y: CGFloat(840 - index * 76)))
            }
            text("SAMPLE", size: 64, bold: true, in: context, at: CGPoint(x: 300, y: 120))
        }
    }

    private static func canvas(top: (Double, Double, Double), bottom: (Double, Double, Double), draw: (CGContext) -> Void) -> CGImage? {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colors = [CGColor(red: bottom.0, green: bottom.1, blue: bottom.2, alpha: 1), CGColor(red: top.0, green: top.1, blue: top.2, alpha: 1)]
        if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: CGFloat(height)), options: [])
        }
        draw(context)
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
