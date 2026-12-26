import Foundation
import CoreGraphics
import ImageIO
import CryptoKit
import UniformTypeIdentifiers

struct Capture: Decodable {
    let src: String
    let sha256: String
}

struct CaptureManifest: Decodable {
    let screenshots: [String: [String: Capture]]
}

struct Variant: Codable {
    let src: String
    let width: Int
    let height: Int
    let bytes: Int
    let sha256: String
}

struct Screenshot: Codable {
    let standard: Variant
    let large: Variant
    let sourceSHA256: String
}

guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: swift Scripts/prepare-web-screenshots.swift website")
}
let website = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
let output = website.appendingPathComponent("assets/screens", isDirectory: true)
let fileManager = FileManager.default
let scratch = try fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask,
    appropriateFor: fileManager.temporaryDirectory, create: true)
defer { try? fileManager.removeItem(at: scratch) }
let manifest = try Data(contentsOf: website.appendingPathComponent("screenshots.json"))
let captures = try JSONDecoder().decode(CaptureManifest.self, from: manifest).screenshots
try fileManager.createDirectory(at: output, withIntermediateDirectories: true)

func hash(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func encode(_ image: CGImage, input: URL, name: String, width: Int) throws -> Variant {
    let height = Int((Double(width) * Double(image.height) / Double(image.width)).rounded())
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    let radius = CGFloat(width) * 0.026
    let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    // Captures of a single window are opaque JPEGs whose corners still hold a
    // little desktop, so they are clipped to a rounded rectangle here. The Trim
    // pair already carries its own transparent rounded panes and gutter, and
    // clipping it again would round the outer corners more than the inner ones.
    let opaque = [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
    if opaque {
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
    }
    context.draw(image, in: bounds)

    let destination = CGImageDestinationCreateWithURL(input as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Failed to encode \(name)") }

    // Lossy WebP at quality 90: measured 42–45 dB PSNR against the lossless
    // render with a mean channel error below 1/255, while the files land at
    // roughly a quarter of the lossless size. `-alpha_q 100` keeps the rounded
    // window masks and the Trim gutter bit-exact, and `-sharp_yuv` avoids the
    // chroma bleeding that lossy WebP otherwise shows on coloured UI labels.
    let webp = output.appendingPathComponent(name)
    let encoder = Process()
    encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    encoder.arguments = ["cwebp", "-quiet", "-q", "90", "-alpha_q", "100", "-m", "6",
                         "-sharp_yuv", "-metadata", "none", input.path, "-o", webp.path]
    try encoder.run()
    encoder.waitUntilExit()
    guard encoder.terminationStatus == 0 else { fatalError("cwebp failed; install webp") }
    let data = try Data(contentsOf: webp)
    return Variant(src: "assets/screens/" + name, width: width, height: height, bytes: data.count, sha256: hash(data))
}

// Trim from v1.6.2 on shows both editor layouts side by side (3136 px wide at 2x),
// so its variants are wider than the single-window captures.
let widths = ["queue": (720, 1120), "trim": (840, 1680), "crop": (520, 840),
              "aspect": (520, 840), "adjust": (520, 840), "export": (600, 960)]
var screenshots: [String: [String: Screenshot]] = [:]
for (kind, localized) in captures {
    let (standard, large) = widths[kind]!
    screenshots[kind] = try localized.mapValues { shot in
        let url = website.appendingPathComponent(shot.src)
        let bytes = try Data(contentsOf: url)
        guard hash(bytes) == shot.sha256,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            fatalError("Invalid capture: \(shot.src)")
        }
        let basename = url.deletingPathExtension().lastPathComponent
        let png = scratch.appendingPathComponent("scaled.png")
        return Screenshot(
            standard: try encode(image, input: png, name: "\(basename)-\(standard).webp", width: standard),
            large: try encode(image, input: png, name: "\(basename)-\(large).webp", width: large),
            sourceSHA256: shot.sha256
        )
    }
}
let json = JSONEncoder()
json.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
try (json.encode(screenshots) + Data("\n".utf8)).write(to: website.appendingPathComponent("web-images.json"), options: .atomic)
