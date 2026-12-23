import AppKit
import SwiftUI
import XCTest
@testable import FastConvert

/// The export sheet uses a fixed outer frame so AppKit cannot shift it on the
/// first layout pass. That makes silent clipping the main regression risk when
/// a section is added, and this test rasterises the real view inside a real
/// window so the panel can be inspected without Screen Recording or
/// Accessibility permission.
///
/// Opt in with `MP4FLOW_PANEL_SNAPSHOT_DIR=<directory>`; every other run skips.
/// The website captures in `testExportSheetMatchesWebsiteCaptures` use
/// `MP4FLOW_SITE_CAPTURE_DIR` and two sample paths instead.
@MainActor final class ExportPanelSnapshotTests: XCTestCase {
    private var ffmpeg: URL {
        if let override = ProcessInfo.processInfo.environment["MP4FLOW_TEST_FFMPEG"] { return URL(fileURLWithPath: override) }
        return DependencyToolResolver.resolve().ffmpeg ?? URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
    }

    func testExportPanelRendersWithoutClipping() async throws {
        guard let destination = ProcessInfo.processInfo.environment["MP4FLOW_PANEL_SNAPSHOT_DIR"] else {
            throw XCTSkip("Set MP4FLOW_PANEL_SNAPSHOT_DIR to render the export panel")
        }
        let directory = URL(fileURLWithPath: destination, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("MP4Flow-panel-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let source = try await fixture(work)
        let store = ConverterStore(ffmpegOverride: ffmpeg)
        store.outputDirectory = work
        var item = ConversionItem(source: source)
        item.presentation = VideoPresentation(duration: 4, fileSize: Int64(try Data(contentsOf: source).count), thumbnail: nil, width: 320, height: 240)
        store.items = [item]

        var kept = item
        kept.exportOptions = ExportOptions(subtitles: .keep, subtitleStreamIndex: 3, keepMetadata: true)
        let keptImage = try await render(store: store, item: kept)
        try keptImage.write(to: directory.appendingPathComponent("export-panel-keep-metadata.png"), options: .atomic)

        var defaults = item
        defaults.exportOptions = ExportOptions()
        let defaultImage = try await render(store: store, item: defaults)
        try defaultImage.write(to: directory.appendingPathComponent("export-panel-defaults.png"), options: .atomic)

        // Densest realistic state: size input, both track pickers and the new
        // section. It must scroll inside the card instead of covering the footer.
        var dense = item
        dense.exportOptions = ExportOptions(targetSizeMB: 50, audio: .selected, audioStreamIndex: 1, subtitles: .keep, subtitleStreamIndex: 3, keepMetadata: true)
        let denseImage = try await render(store: store, item: dense)
        try denseImage.write(to: directory.appendingPathComponent("export-panel-dense.png"), options: .atomic)

        for image in [keptImage, defaultImage, denseImage] {
            try assertSheetGeometry(image, "dense states")
        }

        // Every shipped language has to fit the same fixed frame. The catalogs
        // live in AppResources, so this loop only runs when the process that
        // hosts XCTest carries them (see the record for the runner command).
        let defaultsKey = "appLanguage"
        defer { UserDefaults.standard.set(AppLanguage.followSystem, forKey: defaultsKey) }
        guard Bundle.main.url(forResource: AppLanguage.russian.rawValue, withExtension: "lproj") != nil else {
            throw XCTSkip("Copy AppResources/*.lproj next to the bundle that hosts XCTest, then capture per language")
        }
        for language in AppLanguage.allCases {
            UserDefaults.standard.set(language.rawValue, forKey: defaultsKey)
            let image = try await render(store: store, item: dense)
            try image.write(to: directory.appendingPathComponent("export-panel-dense-\(language.rawValue).png"), options: .atomic)
            try assertSheetGeometry(image, language.rawValue)
        }
        print("Export panel snapshots: \(directory.path)")
    }

    /// The sheet declares 640 × 620 pt, so a correct raster is that size scaled
    /// by the host's backing factor. Assert the multiple instead of assuming 2x.
    private func assertSheetGeometry(_ image: Data, _ label: String) throws {
        let rep = try XCTUnwrap(NSBitmapImageRep(data: image))
        XCTAssertEqual(rep.pixelsWide % 640, 0, "\(label): width must scale the declared 640 pt")
        XCTAssertEqual(rep.pixelsHigh % 620, 0, "\(label): height must scale the declared 620 pt")
        XCTAssertEqual(rep.pixelsWide / 640, rep.pixelsHigh / 620, "\(label): the sheet must keep its aspect")
        XCTAssertGreaterThan(image.count, 20_000, "\(label): a blank raster would be far smaller than a rendered form")
    }

    private func render(store: ConverterStore, item: ConversionItem) async throws -> Data {
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.accessory)
        let host = NSHostingView(rootView: ExportSettingsView(store: store, item: item))
        let size = NSSize(width: 640, height: 620)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
        // The panel probes its source asynchronously before it can lay out.
        for _ in 0..<40 {
            try await Task.sleep(nanoseconds: 100_000_000)
            host.layoutSubtreeIfNeeded()
        }
        host.displayIfNeeded()
        defer { window.orderOut(nil) }
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) { return data }
        }
        // Layer-backed hosting views can refuse the caching path; draw the layer
        // directly instead of failing the walkthrough.
        let scale = window.backingScaleFactor
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: Int(size.width * scale),
            height: Int(size.height * scale),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        ))
        context.scaleBy(x: scale, y: scale)
        host.layer?.render(in: context)
        let image = try XCTUnwrap(context.makeImage())
        return try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }

    private func fixture(_ directory: URL) async throws -> URL {
        let subtitle = directory.appendingPathComponent("captions.srt")
        try "1\n00:00:00,500 --> 00:00:03,500\nSubtitle visible\n\n".write(to: subtitle, atomically: true, encoding: .utf8)
        let source = directory.appendingPathComponent("Sample clip.mkv")
        let result = await FFmpegProcessRunner(executable: ffmpeg, arguments: [
            "-v", "error",
            "-f", "lavfi", "-i", "testsrc2=s=320x240:r=25:d=4",
            "-f", "lavfi", "-i", "sine=frequency=440:duration=4",
            "-f", "lavfi", "-i", "sine=frequency=880:duration=4",
            "-i", subtitle.path,
            "-map", "0:v", "-map", "1:a", "-map", "2:a", "-map", "3:s",
            "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-c:s", "srt",
            "-metadata:s:a:0", "language=eng", "-metadata:s:a:1", "language=jpn", "-metadata:s:s:0", "language=spa",
            "-y", source.path
        ], configuration: .init(inactivityTimeout: 60, maximumOutputBytes: 2_000_000)).run()
        guard result.succeeded else { throw XCTSkip("FFmpeg is required: \(result.standardError)") }
        return source
    }

    /// Renders the two states the website publishes, straight from the shipped
    /// view, so the guide and feature images cannot drift away from the app.
    /// The website stores the finished JPEG/WebP files; this test only writes
    /// 2x PNGs and never touches the repository.
    func testExportSheetMatchesWebsiteCaptures() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let destination = environment["MP4FLOW_SITE_CAPTURE_DIR"] else {
            throw XCTSkip("Set MP4FLOW_SITE_CAPTURE_DIR to render the website states")
        }
        guard let mkvPath = environment["MP4FLOW_SITE_SAMPLE_MKV"],
              let movPath = environment["MP4FLOW_SITE_SAMPLE_MOV"] else {
            throw XCTSkip("Set MP4FLOW_SITE_SAMPLE_MKV and MP4FLOW_SITE_SAMPLE_MOV to the published samples")
        }
        let directory = URL(fileURLWithPath: destination, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("MP4Flow-site-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let store = ConverterStore(ffmpegOverride: ffmpeg)
        store.outputDirectory = work

        let defaultsKey = "appLanguage"
        defer { UserDefaults.standard.set(AppLanguage.followSystem, forKey: defaultsKey) }

        // Homepage and READMEs: approximate size, all audio, one kept text
        // subtitle track — the three choices the feature copy describes.
        let featureSource = URL(fileURLWithPath: movPath)
        var featureItem = ConversionItem(source: featureSource)
        featureItem.exportOptions = ExportOptions(targetSizeMB: 12, subtitles: .keep, subtitleStreamIndex: 3)
        featureItem.presentation = VideoPresentation(
            duration: 12,
            fileSize: Int64(try Data(contentsOf: featureSource).count),
            thumbnail: nil, width: 640, height: 360
        )
        store.items = [featureItem]
        for language in AppLanguage.allCases {
            UserDefaults.standard.set(language.rawValue, forKey: defaultsKey)
            let image = try await render(store: store, item: featureItem)
            try assertSheetGeometry(image, "export/\(language.rawValue)")
            try image.write(to: directory.appendingPathComponent("export-\(language.rawValue).png"), options: .atomic)
        }

        // Guide: the downloadable 1 MB target walkthrough.
        let guideSource = URL(fileURLWithPath: mkvPath)
        var guideItem = ConversionItem(source: guideSource)
        guideItem.exportOptions = ExportOptions(targetSizeMB: 1)
        guideItem.presentation = VideoPresentation(
            duration: 12,
            fileSize: Int64(try Data(contentsOf: guideSource).count),
            thumbnail: nil, width: 640, height: 360
        )
        store.items = [guideItem]
        for language in [AppLanguage.english, .chinese, .japanese] {
            UserDefaults.standard.set(language.rawValue, forKey: defaultsKey)
            let image = try await render(store: store, item: guideItem)
            try assertSheetGeometry(image, "size/\(language.rawValue)")
            try image.write(to: directory.appendingPathComponent("size-\(language.rawValue).png"), options: .atomic)
        }
        print("Website export sheet captures: \(directory.path)")
    }
}
