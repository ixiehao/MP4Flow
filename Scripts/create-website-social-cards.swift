import AppKit
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: swift Scripts/create-website-social-cards.swift website")
}

let website = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let locales = try FileManager.default.contentsOfDirectory(at: website.appendingPathComponent("locales"),
    includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
let assets = website.appendingPathComponent("assets", isDirectory: true)
let icon = NSImage(contentsOf: assets.appendingPathComponent("mp4flow-icon-128.png"))!
let canvas = CGRect(x: 0, y: 0, width: 1200, height: 630)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let textColor = NSColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: 1)
let detailColor = NSColor(srgbRed: 0.71, green: 0.82, blue: 0.98, alpha: 1)

func text(_ string: String, bounds: CGRect, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byWordWrapping
    NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color, .paragraphStyle: paragraph
    ]).draw(in: bounds)
}

for locale in locales {
    let id = locale.deletingPathExtension().lastPathComponent
    let copy = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: locale))
    let screenshot = assets.appendingPathComponent("mp4flow-v150-queue-\(id).jpg")
    guard let preview = NSImage(contentsOf: screenshot),
          let context = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        fatalError("Could not render \(id)")
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    context.interpolationQuality = .high
    NSGradient(starting: NSColor(srgbRed: 0.028, green: 0.076, blue: 0.18, alpha: 1),
               ending: NSColor(srgbRed: 0.09, green: 0.21, blue: 0.46, alpha: 1))!.draw(in: canvas, angle: -20)

    icon.draw(in: CGRect(x: 64, y: 482, width: 76, height: 76))
    text("MP4Flow", bounds: CGRect(x: 156, y: 496, width: 325, height: 48), size: 40, weight: .bold, color: textColor)
    text(copy["nativeLabel"]!, bounds: CGRect(x: 66, y: 423, width: 415, height: 34), size: 25, weight: .semibold, color: detailColor)
    text(copy["heroTitle"]!, bounds: CGRect(x: 64, y: 289, width: 452, height: 128), size: 45, weight: .bold, color: textColor)
    text(copy["lightweightLabel"]!, bounds: CGRect(x: 66, y: 219, width: 445, height: 62), size: 24, weight: .medium, color: detailColor)

    let previewBounds = CGRect(x: 526, y: 100, width: 610, height: 430)
    let scale = min(previewBounds.width / preview.size.width, previewBounds.height / preview.size.height)
    let width = preview.size.width * scale
    let height = preview.size.height * scale
    let frame = CGRect(x: previewBounds.midX - width / 2, y: previewBounds.midY - height / 2, width: width, height: height)
    let mask = NSBezierPath(roundedRect: frame, xRadius: 15, yRadius: 15)
    context.saveGState()
    mask.addClip()
    preview.draw(in: frame)
    context.restoreGState()
    detailColor.withAlphaComponent(0.55).setStroke()
    mask.lineWidth = 1
    mask.stroke()
    text("Tears of Steel · (CC) Blender Foundation | mango.blender.org · CC BY 3.0",
         bounds: CGRect(x: 64, y: 39, width: 1072, height: 23), size: 15, weight: .medium, color: detailColor)

    NSGraphicsContext.restoreGraphicsState()
    // JPEG rather than PNG: the card is an opaque 1200 × 630 gradient with a
    // screenshot inset, so PNG-24 cost ~380 KB while the same pixels fit in
    // ~80 KB at quality 0.88. Every unfurl service reads JPEG, whereas several
    // (Facebook, LinkedIn) ignore WebP.
    let file = assets.appendingPathComponent("share-\(id).jpg")
    let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!,
        [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(file.lastPathComponent)") }
}
