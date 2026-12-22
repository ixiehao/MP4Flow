import Foundation
import CoreGraphics
import ImageIO
import CryptoKit
import UniformTypeIdentifiers

// Turn the 2x PNGs written by
// `Tests/FastConvertTests/ExportPanelSnapshotTests/testExportSheetMatchesWebsiteCaptures`
// into the files the website publishes, and update the capture manifests.
//
// Usage: swift Scripts/prepare-export-capture.swift <png-directory> <website-directory> <version>
//
// The guide catalog is patched by hand with the JSON this script prints, because
// that file keeps its own formatting and key order.

guard CommandLine.arguments.count == 4 else {
    fatalError("Usage: swift Scripts/prepare-export-capture.swift <png-directory> <website-directory> <version>")
}
let captures = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let website = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let version = CommandLine.arguments[3]
guard version.range(of: "^\\d+\\.\\d+\\.\\d+$", options: .regularExpression) != nil else {
    fatalError("Version must look like 1.6.1")
}
let tag = "v" + version.replacingOccurrences(of: ".", with: "")
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("mp4flow-export-capture-\(UUID())", isDirectory: true)
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: scratch) }

func hash(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func load(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fatalError("Cannot read \(url.path)")
    }
    return image
}

/// The sheet declares 640 × 620 pt; the capture is that size at 2x.
func draw(_ image: CGImage, width: Int, height: Int) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

func git(_ arguments: [String]) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["git"] + arguments
    process.currentDirectoryURL = website.deletingLastPathComponent()
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try? process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { return nil }
    return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
}

let languages: [(capture: String, site: String)] = [
    ("en", "en"), ("zh-Hans", "zh"), ("fr", "fr"), ("ru", "ru"), ("es", "es"), ("ja", "ja"), ("ko", "ko")
]
var exportEntries: [String: [String: Any]] = [:]
for (capture, site) in languages {
    let rendered = draw(load(captures.appendingPathComponent("export-\(capture).png")), width: 1280, height: 1240)
    let bytes = NSMutableData()
    let destination = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, rendered, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fatalError("JPEG encode failed for \(site)") }
    let data = bytes as Data
    let name = "mp4flow-\(tag)-export-\(site).jpg"
    try data.write(to: website.appendingPathComponent("assets/\(name)"), options: .atomic)
    exportEntries[site] = ["src": "assets/\(name)", "width": 1280, "height": 1240, "sha256": hash(data)]
    guard data.count < 550 * 1024 else { fatalError("\(name) is too heavy for the page") }
}

var guideEntries: [String: [String: Any]] = [:]
for (capture, site) in [("en", "en"), ("zh-Hans", "zh"), ("ja", "ja")] {
    let scaled = draw(load(captures.appendingPathComponent("size-\(capture).png")), width: 640, height: 620)
    let png = scratch.appendingPathComponent("size-\(site).png")
    let destination = CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, scaled, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("PNG encode failed for \(site)") }
    let webp = scratch.appendingPathComponent("\(tag)-size-\(site).webp")
    let encoder = Process()
    encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    encoder.arguments = ["cwebp", "-quiet", "-lossless", "-m", "6", png.path, "-o", webp.path]
    try encoder.run()
    encoder.waitUntilExit()
    guard encoder.terminationStatus == 0 else { fatalError("cwebp failed; install webp with brew install webp") }
    let data = try Data(contentsOf: webp)
    let name = "tutorials/\(tag)-size-\(site).webp"
    try data.write(to: website.appendingPathComponent("assets/\(name)"), options: .atomic)
    guideEntries[site] = ["src": "assets/\(name)", "width": 640, "height": 620, "sha256": hash(data)]
}

// Manifests: only the export kind and its provenance note change here.
let manifestURL = website.appendingPathComponent("screenshots.json")
var manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as! [String: Any]
var shots = manifest["screenshots"] as! [String: Any]
shots["export"] = exportEntries
manifest["screenshots"] = shots
var notes = manifest["captureNotes"] as? [String: Any] ?? [:]
let formatter = DateFormatter()
formatter.dateFormat = "yyyy-MM-dd"
formatter.timeZone = TimeZone.current
notes["export"] = [
    "appVersion": version,
    "appCommit": git(["rev-parse", "HEAD"]) ?? "unknown",
    "captureDate": formatter.string(from: Date()),
    "method": "Offscreen render of the shipped Export Settings view in a real NSWindow via cacheDisplay; not a screen capture. Switch fills have no accent colour in this path."
]
manifest["captureNotes"] = notes
let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
try manifestData.write(to: manifestURL, options: .atomic)

// Derivatives: the shared script rebuilds every lossless WebP variant from the
// manifest, so it stays the single source of truth for widths and hashes.
let derivatives = Process()
derivatives.executableURL = URL(fileURLWithPath: "/usr/bin/env")
derivatives.arguments = ["swift", "Scripts/prepare-web-screenshots.swift", website.path]
derivatives.currentDirectoryURL = website.deletingLastPathComponent()
try derivatives.run()
derivatives.waitUntilExit()
guard derivatives.terminationStatus == 0 else { fatalError("prepare-web-screenshots.swift failed") }

let guideJSON = try JSONSerialization.data(withJSONObject: guideEntries, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
print("Capture set \(tag) written to \(website.path)")
print("Now set guides[\"mp4-target-size\"].captureVersion to \(version) and replace its three media objects with:")
print(String(data: guideJSON, encoding: .utf8)!)
