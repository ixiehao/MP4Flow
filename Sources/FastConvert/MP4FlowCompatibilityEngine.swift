#if NFP_LIBMPV_COMPATIBILITY
import AppKit
import Combine
import CryptoKit
import Foundation
import NextFramePlayerKit
import UniformTypeIdentifiers

/// A separately delivered, pinned compatibility engine; native media paths do
/// not invoke installation or use the network.
@MainActor
final class MP4FlowCompatibilityEngine: ObservableObject {
    struct Asset: Decodable, Sendable {
        let url: URL
        let fileName: String
        let bytes: Int64
        let sha256: String
        let architecture: String
        let archiveRoot: String
        let sourceURL: URL

        static var bundled: Self? {
            guard let metadata = Bundle.main.url(forResource: "CompatibilityEngine", withExtension: "json"),
                  let data = try? Data(contentsOf: metadata),
                  let asset = try? JSONDecoder().decode(Self.self, from: data),
                  asset.url.scheme == "https", asset.url.host == "github.com",
                  asset.url.path == "/ixiehao/MP4Flow/releases/download/v1.7.0/\(asset.fileName)",
                  asset.architecture == nativeArchitecture,
                  asset.sourceURL == MP4FlowCompatibilityEngine.sourceURL else { return nil }
            return asset
        }

        static var nativeArchitecture: String {
            #if arch(arm64)
            return "arm64"
            #else
            return "x86_64"
            #endif
        }

        func verify(_ archive: URL) throws {
            let values = try archive.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  values.fileSize.map(Int64.init) == bytes,
                  !fileName.contains("/"), fileName.hasSuffix(".zip"),
                  !archiveRoot.contains("/"), !archiveRoot.contains("\\"),
                  !archiveRoot.isEmpty, archiveRoot != ".", archiveRoot != ".." else {
                throw TrustedRuntimeError(code: "COMPONENT_ARCHIVE_MISMATCH")
            }
            let data = try Data(contentsOf: archive, options: .mappedIfSafe)
            guard Int64(data.count) == bytes,
                  SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else {
                throw TrustedRuntimeError(code: "COMPONENT_ARCHIVE_MISMATCH")
            }
        }
    }

    nonisolated static let sourceURL = URL(string: "https://github.com/ixiehao/MP4Flow/releases/download/v1.7.0/MP4Flow-1.7.0-CompatibilitySource.zip")!
    static let shared = MP4FlowCompatibilityEngine()
    static let preferenceKey = "mp4flow.compatibilityEngineDirectory"
    @Published private(set) var isPreparing = false
    private let defaults: UserDefaults
    private let installRoot: URL?
    private let asset: Asset?

    init(defaults: UserDefaults = .standard, installRoot: URL? = nil, asset: Asset? = Asset.bundled) {
        self.defaults = defaults
        self.installRoot = installRoot
        self.asset = asset
    }

    func configured() throws -> CompatibilityRuntime {
        if let location = defaults.string(forKey: Self.preferenceKey) {
            return try verifiedRuntime(at: URL(fileURLWithPath: location, isDirectory: true))
        }
        return try CompatibilityRuntime.configured()
    }

    private func verifiedRuntime(at root: URL) throws -> CompatibilityRuntime {
        let environment = ProcessInfo.processInfo.environment
        var configuration = BackendConfiguration(library: root.appendingPathComponent("runtime/lib/libmpv.2.dylib"))
        configuration.audioOutput = environment["NFP_G0_GUI_AUDIO"] ?? "coreaudio"
        configuration.audioDevice = environment["NFP_G0_GUI_AUDIO_DEVICE"]
        configuration.audioDelay = Double(environment["NFP_G0_GUI_AUDIO_DELAY"] ?? "0") ?? 0
        let runtime = CompatibilityRuntime(configuration: configuration, trustedRoot: root)
        guard runtime.trustedAvailable else {
            throw TrustedRuntimeError(code: runtime.trustedError ?? "TRUSTED_RUNTIME_REJECTED")
        }
        return runtime
    }

    private func installationDirectory() throws -> URL {
        let root: URL
        if let installRoot { root = installRoot }
        else {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            root = support.appendingPathComponent("MP4Flow/CompatibilityEngines", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func stagingDirectory(in root: URL) throws -> URL {
        let staging = root.appendingPathComponent(".install-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return staging
    }

    /// A failed or cancelled attempt cannot replace the previous ready engine.
    func install(archive: URL, asset: Asset) throws -> CompatibilityRuntime {
        let root = try installationDirectory()
        let staging = try stagingDirectory(in: root)
        defer { try? FileManager.default.removeItem(at: staging) }
        let verified = staging.appendingPathComponent("verified.zip")
        try FileManager.default.copyItem(at: archive, to: verified)
        try asset.verify(verified)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", verified.path, staging.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw TrustedRuntimeError(code: "COMPONENT_EXTRACTION_FAILED") }
        let extracted = staging.appendingPathComponent(asset.archiveRoot, isDirectory: true)
        _ = try verifiedRuntime(at: extracted.appendingPathComponent("G0Runtime", isDirectory: true))
        let destination = root.appendingPathComponent("engine-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.moveItem(at: extracted, to: destination)
        do {
            let runtimeRoot = destination.appendingPathComponent("G0Runtime", isDirectory: true)
            let runtime = try verifiedRuntime(at: runtimeRoot)
            defaults.set(runtimeRoot.path, forKey: Self.preferenceKey)
            return runtime
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    func download(_ asset: Asset, language: AppLanguage, showProgress: Bool = true) async throws -> CompatibilityRuntime {
        let root = try installationDirectory()
        let staging = try stagingDirectory(in: root)
        defer { try? FileManager.default.removeItem(at: staging) }
        let archive = staging.appendingPathComponent("download.zip")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        var progress: MP4FlowEngineDownloadPanel?
        defer { progress?.finish() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let task = session.downloadTask(with: asset.url) { temporary, response, error in
                    do {
                        if let error { throw error }
                        guard let response = response as? HTTPURLResponse, response.statusCode == 200, let temporary else {
                            throw URLError(.badServerResponse)
                        }
                        try FileManager.default.moveItem(at: temporary, to: archive)
                        continuation.resume()
                    } catch { continuation.resume(throwing: error) }
                }
                if showProgress { progress = MP4FlowEngineDownloadPanel(task: task, asset: asset, language: language) }
                task.resume()
            }
        } onCancel: { session.invalidateAndCancel() }
        try Task.checkCancellation()
        progress?.finish()
        return try install(archive: archive, asset: asset)
    }

    /// The only production entry that can download: called after the user
    /// presses the compatibility playback button or the Help menu command.
    func prepare(language: AppLanguage, showInstalledStatus: Bool = false) async -> CompatibilityRuntime? {
        if let runtime = try? configured() {
            if showInstalledStatus {
                let alert = NSAlert()
                alert.messageText = language.text("compat.engine.title")
                alert.informativeText = language.text("compat.engine.installed")
                alert.addButton(withTitle: language.text("about.close"))
                alert.runModal()
            }
            return runtime
        }
        guard !isPreparing, let asset else { return nil }
        isPreparing = true
        defer { isPreparing = false }
        let alert = NSAlert()
        alert.messageText = language.text("compat.engine.title")
        alert.informativeText = language.format("compat.engine.prompt", arguments: [language.byteCount(asset.bytes)])
        alert.addButton(withTitle: language.text("compat.engine.download"))
        alert.addButton(withTitle: language.text("compat.engine.local"))
        alert.addButton(withTitle: language.text("取消"))
        let choice = alert.runModal()
        do {
            if choice == .alertFirstButtonReturn {
                return try await download(asset, language: language)
            }
            if choice == .alertSecondButtonReturn {
                let panel = NSOpenPanel()
                panel.title = language.text("compat.engine.local")
                panel.canChooseFiles = true
                panel.canChooseDirectories = false
                panel.allowedContentTypes = [.zip]
                panel.allowsMultipleSelection = false
                guard panel.runModal() == .OK, let archive = panel.url else { return nil }
                return try install(archive: archive, asset: asset)
            }
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { return nil }
            let failure = NSAlert()
            failure.alertStyle = .warning
            failure.messageText = language.text("compat.engine.failed")
            failure.informativeText = (error as? TrustedRuntimeError)?.code ?? error.localizedDescription
            failure.addButton(withTitle: language.text("about.close"))
            failure.runModal()
        }
        return nil
    }
}

/// The transfer panel is owned by the download operation. Closing it cancels
/// only that task; it never touches an already installed engine.
@MainActor
private final class MP4FlowEngineDownloadPanel: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private let indicator = NSProgressIndicator()
    private let detail = NSTextField(labelWithString: "")
    private let task: URLSessionDownloadTask
    private var timer: Timer?

    init(task: URLSessionDownloadTask, asset: MP4FlowCompatibilityEngine.Asset, language: AppLanguage) {
        self.task = task
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 140), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        panel.title = language.text("compat.engine.download")
        panel.delegate = self
        indicator.isIndeterminate = false
        indicator.minValue = 0
        indicator.maxValue = Double(asset.bytes)
        let button = NSButton(title: language.text("取消"), target: self, action: #selector(cancelDownload))
        let stack = NSStackView(views: [detail, indicator, button])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        indicator.widthAnchor.constraint(equalToConstant: 324).isActive = true
        panel.contentView = stack
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.update(bytes: asset.bytes, language: language) }
        }
        update(bytes: asset.bytes, language: language)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    private func update(bytes: Int64, language: AppLanguage) {
        let received = task.countOfBytesReceived
        if received > bytes { task.cancel() }
        indicator.doubleValue = Double(received)
        detail.stringValue = "\(language.byteCount(received)) / \(language.byteCount(bytes))"
    }

    @objc private func cancelDownload() { task.cancel() }
    func windowShouldClose(_ sender: NSWindow) -> Bool { task.cancel(); return false }
    func finish() { timer?.invalidate(); timer = nil; panel.orderOut(nil) }
}
#endif
