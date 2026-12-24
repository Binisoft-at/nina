import Foundation
import CoreGraphics
import NinaCore

// Round 10: the demo screens' meal photo (`photo-camera`, `photo-review`) – no camera in CI and no
// stock photo in the repo: a plate of grilled salmon, rice and broccoli on a wooden table, drawn
// here with Core Graphics (made up; it matches `AIPhotoLog.demoAnswer`). Drawing code, so the
// colours are plain RGB values (DesignLint counts only view colours).

enum PhotoLogSample {
    /// The meal, 1200 × 900 px.
    static let width = 1200
    static let height = 900

    /// The drawn meal (nil only if the device can't make a bitmap).
    static func meal() -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let w = CGFloat(width), h = CGFloat(height)
        drawTable(context, w: w, h: h)
        drawCutlery(context, w: w, h: h)
        let plate = CGRect(x: w * 0.2, y: h * 0.08, width: w * 0.6, height: h * 0.84)
        drawPlate(context, in: plate)
        drawRice(context, around: CGPoint(x: plate.midX - plate.width * 0.17, y: plate.midY + plate.height * 0.12))
        drawSalmon(context, around: CGPoint(x: plate.midX + plate.width * 0.14, y: plate.midY + plate.height * 0.06))
        drawBroccoli(context, around: CGPoint(x: plate.midX - plate.width * 0.02, y: plate.midY - plate.height * 0.22))
        return context.makeImage()
    }

    /// The meal as a JPEG without metadata (the demo's photo and thumbnail).
    static func mealJPEG(longEdge: Int? = nil) -> Data? {
        guard let image = meal() else { return nil }
        guard let longEdge, longEdge < width else { return BodyPhotoImages.jpeg(image, quality: 0.8) }
        let scale = Double(longEdge) / Double(width)
        let small = PhotoLogStill.scaled(image, width: longEdge, height: Int((Double(height) * scale).rounded()))
        return small.flatMap { BodyPhotoImages.jpeg($0, quality: 0.8) }
    }

    /// The demo's prepared photo, as the camera would hand it to Nina.
    static func prepared() -> PhotoLogStill.Prepared? {
        guard let image = meal(), let photo = BodyPhotoImages.jpeg(image, quality: 0.8) else { return nil }
        return PhotoLogStill.Prepared(photo: AIPhotoPrep.Photo(data: photo, width: width, height: height),
                                      thumbnail: PhotoLogStill.thumbnail(image))
    }

    // MARK: Drawing

    private static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    private static func drawTable(_ context: CGContext, w: CGFloat, h: CGFloat) {
        context.setFillColor(color(0.55, 0.38, 0.25))
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // Boards and a little grain.
        for index in 0..<6 {
            let y = CGFloat(index) * h / 6
            context.setFillColor(color(0.5 + CGFloat(index % 2) * 0.05, 0.34 + CGFloat(index % 3) * 0.02, 0.22))
            context.fill(CGRect(x: 0, y: y, width: w, height: h / 6 - 4))
            context.setStrokeColor(color(0.42, 0.28, 0.18, 0.5))
            context.setLineWidth(2)
            for line in 0..<4 {
                let lineY = y + CGFloat(line + 1) * h / 30
                context.move(to: CGPoint(x: 0, y: lineY))
                context.addCurve(to: CGPoint(x: w, y: lineY + 6), control1: CGPoint(x: w * 0.3, y: lineY + 10),
                                 control2: CGPoint(x: w * 0.7, y: lineY - 8))
                context.strokePath()
            }
        }
    }

    private static func drawCutlery(_ context: CGContext, w: CGFloat, h: CGFloat) {
        context.setFillColor(color(0.82, 0.83, 0.85))
        // A fork on the left, a knife on the right.
        let fork = CGPath(roundedRect: CGRect(x: w * 0.1, y: h * 0.15, width: 22, height: h * 0.55), cornerWidth: 10, cornerHeight: 10,
                          transform: nil)
        context.addPath(fork)
        context.fillPath()
        for tine in 0..<4 {
            context.fill(CGRect(x: w * 0.1 - 12 + CGFloat(tine) * 15, y: h * 0.68, width: 7, height: h * 0.12))
        }
        let knife = CGPath(roundedRect: CGRect(x: w * 0.88, y: h * 0.12, width: 26, height: h * 0.7), cornerWidth: 13, cornerHeight: 13,
                           transform: nil)
        context.addPath(knife)
        context.fillPath()
    }

    private static func drawPlate(_ context: CGContext, in rect: CGRect) {
        context.setFillColor(color(0.2, 0.12, 0.08, 0.35))
        context.fillEllipse(in: rect.offsetBy(dx: 10, dy: -14))
        context.setFillColor(color(0.96, 0.96, 0.95))
        context.fillEllipse(in: rect)
        context.setFillColor(color(0.99, 0.99, 0.98))
        context.fillEllipse(in: rect.insetBy(dx: rect.width * 0.09, dy: rect.height * 0.09))
    }

    private static func drawRice(_ context: CGContext, around center: CGPoint) {
        context.setFillColor(color(0.93, 0.91, 0.85))
        context.fillEllipse(in: CGRect(x: center.x - 120, y: center.y - 85, width: 240, height: 170))
        // Grains.
        var seed: UInt64 = 7
        func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        for _ in 0..<160 {
            let angle = next() * .pi * 2
            let radius = sqrt(next())
            let x = center.x + cos(angle) * radius * 110
            let y = center.y + sin(angle) * radius * 75
            context.setFillColor(color(0.99, 0.98, 0.95))
            context.saveGState()
            context.translateBy(x: x, y: y)
            context.rotate(by: next() * .pi)
            context.fillEllipse(in: CGRect(x: -9, y: -3.5, width: 18, height: 7))
            context.restoreGState()
        }
    }

    private static func drawSalmon(_ context: CGContext, around center: CGPoint) {
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: -0.25)
        let fillet = CGPath(roundedRect: CGRect(x: -125, y: -70, width: 250, height: 140), cornerWidth: 60, cornerHeight: 60,
                            transform: nil)
        context.setFillColor(color(0.93, 0.5, 0.38))
        context.addPath(fillet)
        context.fillPath()
        // The pale lines of the fillet and the grill marks.
        context.setStrokeColor(color(0.99, 0.78, 0.68))
        context.setLineWidth(6)
        for index in 0..<5 {
            let x = -80 + CGFloat(index) * 40
            context.move(to: CGPoint(x: x, y: -60))
            context.addQuadCurve(to: CGPoint(x: x + 10, y: 60), control: CGPoint(x: x + 30, y: 0))
            context.strokePath()
        }
        context.setStrokeColor(color(0.45, 0.22, 0.14, 0.7))
        context.setLineWidth(9)
        for index in 0..<3 {
            let y = -35 + CGFloat(index) * 35
            context.move(to: CGPoint(x: -95, y: y - 15))
            context.addLine(to: CGPoint(x: 95, y: y + 15))
            context.strokePath()
        }
        context.restoreGState()
        // A lemon wedge.
        context.setFillColor(color(0.98, 0.86, 0.3))
        context.move(to: CGPoint(x: center.x + 120, y: center.y + 90))
        context.addArc(center: CGPoint(x: center.x + 120, y: center.y + 90), radius: 55, startAngle: .pi * 0.15,
                       endAngle: .pi * 0.65, clockwise: false)
        context.closePath()
        context.fillPath()
    }

    private static func drawBroccoli(_ context: CGContext, around center: CGPoint) {
        let florets: [(CGFloat, CGFloat, CGFloat)] = [(-110, 10, 46), (-40, 30, 54), (35, 5, 50), (100, 25, 44), (-70, -40, 42),
                                                      (10, -45, 48), (80, -35, 40)]
        for (dx, dy, size) in florets {
            context.setFillColor(color(0.55, 0.72, 0.42))
            context.fill(CGRect(x: center.x + dx - 8, y: center.y + dy - size, width: 16, height: size))
            for (index, offset) in [(-0.45, 0.1), (0.0, 0.35), (0.45, 0.1), (0.0, -0.1)].enumerated() {
                let shade = 0.3 + CGFloat(index % 2) * 0.06
                context.setFillColor(color(0.16, shade + 0.18, 0.14))
                let radius = size * 0.5
                context.fillEllipse(in: CGRect(x: center.x + dx + CGFloat(offset.0) * size - radius,
                                               y: center.y + dy + CGFloat(offset.1) * size - radius,
                                               width: radius * 2, height: radius * 2))
            }
        }
    }
}
