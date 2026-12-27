import AppKit
import CoreMedia
import Foundation
import SwiftUI
import VideoToolbox

/// Match the converter's executable selection exactly: ffprobe must come from
/// the selected FFmpeg installation, not an unrelated later search directory.
/// Existing, unusable candidates are retained only for failure diagnostics.
enum DependencyToolResolver {
    // Prefer the Homebrew prefix native to this executable, including Intel
    // builds running under Rosetta. Do not infer encoder capabilities from the
    // prefix or CPU: health checks still open real VideoToolbox sessions.
    // ffmpeg-full is keg-only; no force-linking or user installation changes.
    static let defaultDirectories: [URL] = {
#if arch(arm64)
        let prefixes = ["/opt/homebrew", "/usr/local"]
#else
        let prefixes = ["/usr/local", "/opt/homebrew"]
#endif
        return (prefixes.flatMap { ["\($0)/opt/ffmpeg-full/bin", "\($0)/bin"] }
            + ["/opt/local/bin", "/usr/bin"]).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }()

    static func isExecutable(_ candidate: URL) -> Bool {
        // Directory search permission also passes isExecutableFile. Resolve
        // links so real Homebrew binaries and scripts remain valid candidates.
        guard FileManager.default.isExecutableFile(atPath: candidate.path) else { return false }
        let target = candidate.resolvingSymlinksInPath()
        return (try? target.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    }

    static func resolve(in directories: [URL] = defaultDirectories) -> (ffmpeg: URL?, ffprobe: URL?) {
        let candidates = directories.map { $0.appendingPathComponent("ffmpeg") }
        // A partially removed ffmpeg-full installation must not hide a complete
        // installation later in the search. Select the pair together, never
        // borrow ffprobe from a different distribution. If no pair works, keep
        // the original candidate and its own sibling for accurate diagnostics.
        let complete = candidates.first {
            isExecutable($0) && isExecutable($0.deletingLastPathComponent().appendingPathComponent("ffprobe"))
        }
        let ffmpeg = complete ?? candidates.first(where: isExecutable)
            ?? candidates.first { FileManager.default.fileExists(atPath: $0.path) }
        let sibling = ffmpeg?.deletingLastPathComponent().appendingPathComponent("ffprobe")
        let ffprobe = sibling.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        return (ffmpeg, ffprobe)
    }
}

/// A lightweight preflight for the local tools and folders MP4Flow needs.
///
/// This intentionally runs outside `ConverterStore`: checking an executable or
/// a network-mounted output folder must never delay queue editing or conversion.
@MainActor
final class DependencyHealthMonitor: ObservableObject {
    @Published private(set) var report = DependencyHealthReport.checking
    @Published private(set) var isChecking = false
    @Published private(set) var isInstalling = false
    @Published private(set) var installOutcome: DependencyInstaller.Outcome?
    @Published var prefersFullFormula = false

    private let toolDirectories: [URL]
    private let brewCandidates: [URL]
    private var latestRequest = DependencyHealthRequest(outputDirectory: nil, sourceDirectories: [])
    private var refreshTask: Task<Void, Never>?
    private var cachedTools: DependencyHealthReport?
    private var toolProbeTask: Task<DependencyHealthReport, Never>?

    init(toolDirectories: [URL] = DependencyToolResolver.defaultDirectories,
         brewCandidates: [URL] = DependencyInstaller.brewCandidates) {
        self.toolDirectories = toolDirectories
        self.brewCandidates = brewCandidates
    }

    /// Folder checks may reuse validated executables. A forced tool check
    /// invalidates them immediately, even while the previous report is visible.
    var hasVerifiedTools: Bool {
        !isInstalling && cachedTools?.toolsReady == true
    }

    var canContinueConversion: Bool {
        !isChecking && hasVerifiedTools
    }

    func install() {
        guard !isInstalling, !isChecking, report.needsFFmpegInstall else { return }
        installOutcome = nil
        isInstalling = true
        let damagedFFmpeg = report.ffmpeg.path
        let preferFull = prefersFullFormula
        let candidates = brewCandidates
        Task { [weak self] in
            let outcome = await DependencyInstaller.install(damagedFFmpeg: damagedFFmpeg, preferFull: preferFull, candidates: candidates)
            guard let self else { return }
            installOutcome = outcome
            isInstalling = false
            refresh(outputDirectory: latestRequest.outputDirectory,
                    sourceDirectories: latestRequest.sourceDirectories, forceToolCheck: true)
        }
    }

    func clearInstallOutcome() {
        installOutcome = nil
    }

    func refresh(outputDirectory: URL?, sourceDirectories: [URL], forceToolCheck: Bool = false) {
        let request = DependencyHealthRequest(outputDirectory: outputDirectory, sourceDirectories: sourceDirectories)
        latestRequest = request
        // Queue edits during installation are applied to the post-install check.
        guard !isInstalling else { return }
        refreshTask?.cancel()
        isChecking = true
        if forceToolCheck {
            toolProbeTask?.cancel()
            cachedTools = nil
            toolProbeTask = nil
        }

        let directories = toolDirectories
        let previous = cachedTools
        if previous == nil && toolProbeTask == nil {
            // A shared in-flight probe prevents rapid queue edits from starting
            // overlapping FFmpeg and VideoToolbox checks.
            toolProbeTask = Task {
                await DependencyHealthProbe.inspect(
                    DependencyHealthRequest(outputDirectory: nil, sourceDirectories: []),
                    previous: nil, directories: directories
                )
            }
        }
        let probe = toolProbeTask
        refreshTask = Task { [weak self] in
            // A batch of newly added files can publish several count changes in
            // succession. Only the last one needs a full directory check.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let tools: DependencyHealthReport
            if let previous {
                tools = previous
            } else if let probe {
                tools = await probe.value
            } else {
                return
            }
            guard !Task.isCancelled else { return }
            let report = await DependencyHealthProbe.inspect(request, previous: tools, directories: directories)
            guard !Task.isCancelled else { return }
            self?.report = report
            // A manual installation may have repaired both tools after an
            // earlier failed attempt; do not present the old error as current.
            if report.toolsReady, self?.installOutcome != .installed {
                self?.installOutcome = nil
            }
            self?.cachedTools = report
            self?.toolProbeTask = nil
            self?.isChecking = false
        }
    }

    deinit {
        refreshTask?.cancel()
        toolProbeTask?.cancel()
    }
}

private struct DependencyHealthRequest: Sendable {
    let outputDirectory: URL?
    let sourceDirectories: [URL]
}

enum DependencyHealthLevel: Sendable {
    case checking
    case ready
    case warning
    case failed
}

struct ExecutableHealth: Sendable {
    let level: DependencyHealthLevel
    let path: String?
    let version: String?
}

struct VideoToolboxHealth: Sendable {
    let level: DependencyHealthLevel
    let h264Available: Bool
    let hevcAvailable: Bool
}

struct OutputDirectoryHealth: Sendable {
    let level: DependencyHealthLevel
    let checkedDirectoryCount: Int
    let unavailableDirectoryNames: [String]
    let availableBytes: Int64?
}

struct DependencyHealthReport: Sendable {
    let ffmpeg: ExecutableHealth
    let ffprobe: ExecutableHealth
    let videoToolbox: VideoToolboxHealth
    let output: OutputDirectoryHealth

    static let checking = DependencyHealthReport(
        ffmpeg: ExecutableHealth(level: .checking, path: nil, version: nil),
        ffprobe: ExecutableHealth(level: .checking, path: nil, version: nil),
        videoToolbox: VideoToolboxHealth(level: .checking, h264Available: false, hevcAvailable: false),
        output: OutputDirectoryHealth(level: .checking, checkedDirectoryCount: 0, unavailableDirectoryNames: [], availableBytes: nil)
    )

    var overallLevel: DependencyHealthLevel {
        if ffmpeg.level == .failed || ffprobe.level == .failed || output.level == .failed { return .failed }
        if ffmpeg.level == .warning || ffprobe.level == .warning || videoToolbox.level == .warning || output.level == .warning { return .warning }
        if ffmpeg.level == .checking || ffprobe.level == .checking || videoToolbox.level == .checking || output.level == .checking { return .checking }
        return .ready
    }

    var toolsReady: Bool { ffmpeg.level == .ready && ffprobe.level == .ready }
    var needsFFmpegInstall: Bool { ffmpeg.level == .failed || ffprobe.level == .failed }
}

private enum DependencyHealthProbe {

    static func inspect(_ request: DependencyHealthRequest, previous: DependencyHealthReport?, directories: [URL]) async -> DependencyHealthReport {
        let inspection = Task.detached(priority: .utility) {
            guard !Task.isCancelled else { return DependencyHealthReport.checking }
            let ffmpeg: ExecutableHealth
            let ffprobe: ExecutableHealth
            let hardware: VideoToolboxHealth
            if let previous {
                ffmpeg = previous.ffmpeg
                ffprobe = previous.ffprobe
                hardware = previous.videoToolbox
            } else {
                let tools = DependencyToolResolver.resolve(in: directories)
                ffmpeg = await inspectExecutable(named: "ffmpeg", at: tools.ffmpeg)
                guard !Task.isCancelled else { return DependencyHealthReport.checking }
                ffprobe = await inspectExecutable(named: "ffprobe", at: tools.ffprobe)
                guard !Task.isCancelled else { return DependencyHealthReport.checking }
                let encoders: String?
                if ffmpeg.level == .ready, let path = ffmpeg.path {
                    let result = await run(URL(fileURLWithPath: path), arguments: ["-hide_banner", "-encoders"], timeout: 4)
                    encoders = result.succeeded ? result.output.lowercased() : nil
                } else {
                    encoders = nil
                }
                guard !Task.isCancelled else { return DependencyHealthReport.checking }

                // A system codec alone is not enough: FFmpeg must also expose the
                // matching encoder before MP4Flow can use the hardware path.
                let h264System = isHardwareEncoderAvailable(codec: kCMVideoCodecType_H264)
                let hevcSystem = isHardwareEncoderAvailable(codec: kCMVideoCodecType_HEVC)
                let h264Available = h264System && (encoders?.contains("h264_videotoolbox") == true)
                let hevcAvailable = hevcSystem && (encoders?.contains("hevc_videotoolbox") == true)
                hardware = VideoToolboxHealth(
                    level: h264Available || hevcAvailable ? .ready : .warning,
                    h264Available: h264Available,
                    hevcAvailable: hevcAvailable
                )
            }

            return DependencyHealthReport(
                ffmpeg: ffmpeg,
                ffprobe: ffprobe,
                videoToolbox: hardware,
                output: inspectOutput(request)
            )
        }
        // Detached work must receive cancellation from forced refresh/deinit.
        return await withTaskCancellationHandler {
            await inspection.value
        } onCancel: {
            inspection.cancel()
        }
    }

    private static func inspectExecutable(named name: String, at executable: URL?) async -> ExecutableHealth {
        guard let executable else {
            return ExecutableHealth(level: .failed, path: nil, version: nil)
        }

        guard DependencyToolResolver.isExecutable(executable) else {
            return ExecutableHealth(level: .failed, path: executable.path, version: nil)
        }

        let result = await run(executable, arguments: ["-version"], timeout: 3)
        guard result.succeeded else {
            return ExecutableHealth(level: .failed, path: executable.path, version: nil)
        }

        return ExecutableHealth(
            level: .ready,
            path: executable.path,
            version: version(in: result.output, toolName: name)
        )
    }

    private static func version(in output: String, toolName: String) -> String? {
        guard let firstLine = output.split(whereSeparator: \.isNewline).first else { return nil }
        let marker = "\(toolName) version "
        guard let range = firstLine.range(of: marker) else { return String(firstLine) }
        return firstLine[range.upperBound...].split(separator: " ").first.map(String.init)
    }

    private static func inspectOutput(_ request: DependencyHealthRequest) -> OutputDirectoryHealth {
        let directories: [URL]
        if let outputDirectory = request.outputDirectory {
            directories = [outputDirectory]
        } else {
            directories = Array(Set(request.sourceDirectories.map {
                $0.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            })).sorted { $0.path < $1.path }
        }

        guard !directories.isEmpty else {
            // The source-folder destination is not known until the user adds
            // media. Treat this as deferred rather than a warning: probing an
            // empty or network-backed location at launch adds noise and can
            // make the app feel stalled.
            return OutputDirectoryHealth(
                level: .ready,
                checkedDirectoryCount: 0,
                unavailableDirectoryNames: [],
                availableBytes: nil
            )
        }

        var unavailable: [String] = []
        var minimumAvailable: Int64?
        for directory in directories {
            let result = inspectDirectory(directory)
            if !result.isWritable { unavailable.append(directory.lastPathComponent) }
            if let bytes = result.availableBytes {
                minimumAvailable = min(minimumAvailable ?? bytes, bytes)
            }
        }

        if !unavailable.isEmpty {
            return OutputDirectoryHealth(
                level: .failed,
                checkedDirectoryCount: directories.count,
                unavailableDirectoryNames: unavailable,
                availableBytes: minimumAvailable
            )
        }

        // We cannot accurately estimate every codec's final file size here.
        // Half a GB is enough to flag likely failures without blocking a user.
        let level: DependencyHealthLevel = (minimumAvailable ?? Int64.max) < 512 * 1_024 * 1_024 ? .warning : .ready
        return OutputDirectoryHealth(
            level: level,
            checkedDirectoryCount: directories.count,
            unavailableDirectoryNames: [],
            availableBytes: minimumAvailable
        )
    }

    private static func inspectDirectory(_ directory: URL) -> (isWritable: Bool, availableBytes: Int64?) {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return (false, nil)
        }

        let testFile = directory.appendingPathComponent(".mp4flow-write-check-\(UUID().uuidString)")
        let isWritable = fileManager.createFile(atPath: testFile.path, contents: Data(), attributes: nil)
        if isWritable { try? fileManager.removeItem(at: testFile) }

        let attributes = try? fileManager.attributesOfFileSystem(forPath: directory.path)
        let available = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
        return (isWritable, available)
    }

    /// Creating a tiny, hardware-required VideoToolbox session verifies the
    /// system encoder rather than inferring support from a Mac model name.
    private static func isHardwareEncoderAvailable(codec: CMVideoCodecType) -> Bool {
        let specification: CFDictionary = [
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true
        ] as CFDictionary
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil,
            width: 640,
            height: 360,
            codecType: codec,
            encoderSpecification: specification,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &session
        )
        guard status == noErr else { return false }
        if let session { VTCompressionSessionInvalidate(session) }
        return true
    }

    private static func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async -> CommandResult {
        let result = await DependencyHealthCommand.run(executable, arguments: arguments, timeout: timeout)
        return CommandResult(
            succeeded: result.succeeded,
            output: String(decoding: result.standardOutput, as: UTF8.self) + result.standardError
        )
    }
}

/// Health probes use the same EOF/termination ownership as conversion. Keep a
/// total deadline too: a broken executable printing forever is still unhealthy.
enum DependencyHealthCommand {
    static func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async -> FFmpegProcessRunner.Result {
        let runner = FFmpegProcessRunner(
            executable: executable,
            arguments: arguments,
            configuration: .init(
                inactivityTimeout: timeout,
                terminationGrace: 0.5,
                pollingInterval: 0.05,
                maximumOutputBytes: 128 * 1_024,
                maximumErrorBytes: 16 * 1_024
            )
        )
        let deadline = Task.detached(priority: .utility) {
            do { try await Task.sleep(for: .seconds(timeout)) }
            catch { return }
            runner.cancel()
        }
        defer { deadline.cancel() }
        return await runner.run()
    }
}

private struct CommandResult: Sendable {
    let succeeded: Bool
    let output: String
}

struct DependencyHealthStatusBar: View {
    @ObservedObject var monitor: DependencyHealthMonitor
    let refresh: () -> Void
    let openDetails: () -> Void
    let openHomebrewWebsite: () -> Void
    let startConversion: (() -> Bool)?
    @Binding var isShowingDetails: Bool

    var body: some View {
        HStack(spacing: 8) {
            TablerIcon(name: statusIcon(for: displayedLevel), color: color(for: displayedLevel))
                .frame(width: 15, height: 15)
                .rotationEffect(monitor.isChecking ? .degrees(-75) : .zero)
            Text(compactSummary)
                .font(AppFont.caption)
                .foregroundStyle(BrandColor.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Button(action: openDetails) {
                healthActionMark(.healthCheck)
            }
            .buttonStyle(.plain)
            .help(L10n.text("环境体检"))
            .accessibilityLabel(L10n.text("环境体检"))
            Button {
                refresh()
            } label: {
                healthActionMark(.refresh)
                    .opacity(monitor.isChecking ? 0.45 : 1)
            }
            .buttonStyle(.plain)
            .disabled(monitor.isChecking || monitor.isInstalling)
            .help(L10n.text("重新检查"))
            .accessibilityLabel(L10n.text("重新检查"))
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(backgroundColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(color(for: displayedLevel).opacity(0.24), lineWidth: 1)
        }
        .sheet(isPresented: $isShowingDetails) {
            DependencyHealthSheet(
                monitor: monitor,
                refresh: refresh,
                openHomebrewWebsite: openHomebrewWebsite,
                startConversion: startConversion
            )
        }
    }

    private var compactSummary: String {
        let report = monitor.report
        if monitor.isInstalling { return L10n.text("正在安装依赖…") }
        if monitor.isChecking { return L10n.text("正在检查转换环境…") }
        if report.ffmpeg.level == .failed { return L10n.text(report.ffmpeg.path == nil ? "需要安装 FFmpeg" : "FFmpeg 无法运行") }
        if report.ffprobe.level == .failed { return L10n.text(report.ffprobe.path == nil ? "FFprobe 不可用" : "FFprobe 无法运行") }
        if report.output.level == .failed { return L10n.text("输出位置不可写") }
        if report.output.level == .warning { return L10n.text("可用空间较少") }
        if report.videoToolbox.level == .warning { return L10n.text("硬件加速不可用，仍可转换") }
        return L10n.format("FFmpeg %@ 已就绪", report.ffmpeg.version ?? "—")
    }

    private var displayedLevel: DependencyHealthLevel {
        monitor.isChecking || monitor.isInstalling ? .checking : monitor.report.overallLevel
    }

    private var backgroundColor: Color {
        switch displayedLevel {
        case .failed: .red.opacity(0.08)
        case .warning: BrandColor.warningBackground.opacity(0.62)
        case .ready, .checking: BrandColor.surface
        }
    }

    private func healthActionMark(_ kind: MarkKind) -> some View {
        Mark(kind: kind, color: BrandColor.blue)
            .frame(width: 15, height: 15)
            .frame(width: 30, height: 30)
            .background(BrandColor.blue.opacity(0.075), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BrandColor.blue.opacity(0.10), lineWidth: 1) }
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

private struct DependencyHealthSheet: View {
    @ObservedObject var monitor: DependencyHealthMonitor
    let refresh: () -> Void
    let openHomebrewWebsite: () -> Void
    let startConversion: (() -> Bool)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    private var installing: Bool { monitor.isInstalling }
    private var installOutcome: DependencyInstaller.Outcome? { monitor.installOutcome }

    private var canChooseFullFormula: Bool { monitor.report.ffmpeg.path == nil }
    private var secondaryText: Color { colorScheme == .dark ? .secondary : BrandColor.textSecondary }
    private var darkCardSurface: Color { .primary.opacity(0.08) }

    private var installButtonTitle: String {
        if installing { return "正在安装依赖…" }
        if case .failed = installOutcome { return "重试安装" }
        return "一键安装依赖"
    }

    private var installMessage: String? {
        switch installOutcome {
        case .homebrewMissing:
            return "未找到 Homebrew。请先从官网下载并安装，然后回来重试。"
        case .installed where monitor.isChecking:
            return "安装命令已完成，正在重新检查。"
        case .installed where monitor.report.needsFFmpegInstall:
            return "安装后仍无法使用 FFmpeg 或 ffprobe。请查看上方的检测结果。"
        case .installed:
            return "FFmpeg 和 ffprobe 已就绪。"
        case .failed:
            return "安装未完成。请检查网络和 Homebrew 权限后重试，或使用终端安装。"
        case nil:
            return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header.fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .vertical) {
                details.fixedSize(horizontal: false, vertical: true)
                ScrollView { details }
            }
            if let installMessage {
                Text(L10n.text(installMessage))
                    .font(AppFont.caption)
                    .foregroundStyle(secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if monitor.report.needsFFmpegInstall {
                installActions.fixedSize(horizontal: false, vertical: true)
            }
            footer.fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(width: 540)
        .frame(maxHeight: 600)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Mark(kind: .healthCheck, color: color(for: monitor.isChecking ? .checking : monitor.report.overallLevel))
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("环境体检"))
                    .font(.system(size: 18, weight: .bold))
                Text(L10n.text("检查本机转换依赖与硬件编码；输出位置在添加视频后检查。"))
                    .font(AppFont.caption)
                    .foregroundStyle(secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button {
                monitor.clearInstallOutcome()
                refresh()
            } label: {
                HStack(spacing: 6) {
                    Mark(kind: .refresh, color: BrandColor.blue).frame(width: 13, height: 13)
                    Text(L10n.text("重新检查"))
                }
            }
                .buttonStyle(HealthSheetActionButtonStyle(primary: false))
                .disabled(installing || monitor.isChecking)
                .fixedSize()
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            if monitor.isChecking {
                HStack(spacing: 9) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L10n.text("正在检查…"))
                        .font(AppFont.captionMedium)
                        .foregroundStyle(secondaryText)
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .center)
            }

            healthRow(
                title: "FFmpeg",
                level: monitor.report.ffmpeg.level,
                detail: executableDetail(monitor.report.ffmpeg),
                fix: nil
            )
            healthRow(
                title: "FFprobe",
                level: monitor.report.ffprobe.level,
                detail: executableDetail(monitor.report.ffprobe),
                fix: nil
            )
            healthRow(
                title: "VideoToolbox",
                level: monitor.report.videoToolbox.level,
                detail: hardwareDetail,
                fix: monitor.report.videoToolbox.level == .warning ? L10n.text("需要重新编码时将使用软件处理，速度可能较慢。") : nil
            )
            if monitor.report.output.checkedDirectoryCount > 0 || monitor.report.output.level == .failed {
                healthRow(
                    title: L10n.text("输出位置"),
                    level: monitor.report.output.level,
                    detail: outputDetail,
                    fix: outputFix
                )
            }

            if case .failed(let detail) = installOutcome, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(secondaryText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("处理策略"))
                    .font(AppFont.captionMedium)
                Text(L10n.text("智能转换优先直封装。默认保留全部音轨；音轨、字幕以及元数据与章节可在导出设置中选择。仅输出第一路实际视频，HDR 转码会提示。"))
                    .font(AppFont.caption)
                    .foregroundStyle(secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(colorScheme == .dark ? darkCardSurface : BrandColor.selectSurface,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private var installActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            if canChooseFullFormula {
                Toggle(isOn: $monitor.prefersFullFormula) {
                    Text(L10n.text("安装 ffmpeg-full（支持烧录文字字幕）"))
                        .font(AppFont.caption)
                        .foregroundStyle(secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.checkbox)
                .disabled(installing || monitor.isChecking)
            }
            HStack(spacing: 8) {
                Button {
                    monitor.install()
                } label: {
                    HStack(spacing: 8) {
                        if installing { ProgressView().controlSize(.small) }
                        Text(L10n.text(installButtonTitle))
                    }
                }
                .buttonStyle(HealthSheetActionButtonStyle(primary: true))
                .disabled(installing || monitor.isChecking)
                Spacer(minLength: 0)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if monitor.report.needsFFmpegInstall {
                Button(L10n.text("复制安装命令")) {
                    let path = monitor.report.ffmpeg.path
                    let command = path == nil ? "brew install " : "brew reinstall "
                    let formula = DependencyInstaller.formula(for: path, preferFull: monitor.prefersFullFormula)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command + formula, forType: .string)
                }
                    .buttonStyle(HealthSheetActionButtonStyle(primary: false))
                Button(L10n.text("打开 Homebrew 官网")) { openHomebrewWebsite() }
                    .buttonStyle(HealthSheetActionButtonStyle(primary: false))
            }
            Spacer()
            let canContinue = startConversion != nil && monitor.canContinueConversion
            Button(L10n.text(installing ? "稍后再说" : "完成")) { dismiss() }
                .buttonStyle(HealthSheetActionButtonStyle(primary: !canContinue))
            if let startConversion, canContinue {
                Button(L10n.text("开始转换")) {
                    if startConversion() { dismiss() }
                }
                .buttonStyle(HealthSheetActionButtonStyle(primary: true))
            }
        }
    }

    @ViewBuilder
    private func healthRow(title: String, level: DependencyHealthLevel, detail: String, fix: String?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            TablerIcon(name: statusIcon(for: level), color: color(for: level))
                .frame(width: 16, height: 16)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(AppFont.captionMedium)
                Text(detail)
                    .font(AppFont.caption)
                    .foregroundStyle(secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let fix {
                    Text(fix)
                        .font(AppFont.caption)
                        .foregroundStyle(level == .failed ? .red : BrandColor.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(colorScheme == .dark ? darkCardSurface : BrandColor.canvas,
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(colorScheme == .dark ? Color.primary.opacity(0.15) : BrandColor.stroke.opacity(0.72), lineWidth: 1)
        }
    }

    private func executableDetail(_ executable: ExecutableHealth) -> String {
        guard let path = executable.path else { return L10n.text("未找到") }
        if let version = executable.version { return L10n.format("版本：%@ · %@", version, path) }
        return L10n.format("路径：%@", path)
    }

    private var hardwareDetail: String {
        let health = monitor.report.videoToolbox
        let codecs = [
            health.h264Available ? "H.264" : nil,
            health.hevcAvailable ? "HEVC" : nil
        ].compactMap { $0 }
        if codecs.isEmpty { return L10n.text("未检测到可用的 FFmpeg VideoToolbox 编码器。") }
        return L10n.format("可用硬件编码：%@。", codecs.joined(separator: " / "))
    }

    private var outputDetail: String {
        let output = monitor.report.output
        if output.level == .failed {
            let names = L10n.list(Array(output.unavailableDirectoryNames.prefix(2)))
            return L10n.format("已检查 %d 个文件夹；无法写入：%@", output.checkedDirectoryCount, names)
        }
        var result = L10n.format("已检查 %d 个输出文件夹，可写。", output.checkedDirectoryCount)
        if let bytes = output.availableBytes {
            result += " " + L10n.format("可用空间：%@", L10n.byteCount(bytes))
        }
        return result
    }

    private var outputFix: String? {
        switch monitor.report.output.level {
        case .failed: return L10n.text("请选择可写的文件夹或检查磁盘权限。")
        case .warning where monitor.report.output.checkedDirectoryCount > 0:
            return L10n.text("可用空间较少；建议至少保留 1 GB。")
        default: return nil
        }
    }
}

/// Matches the compact visual language used by MP4Flow's editor actions,
/// without inheriting AppKit's mismatched bordered-button metrics.
private struct HealthSheetActionButtonStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.captionMedium)
            .foregroundStyle(primary ? Color.white : BrandColor.blue)
            .lineLimit(1)
            .padding(.horizontal, primary ? 14 : 12)
            .frame(minHeight: 34)
            .background(background(pressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(primary ? Color.clear : BrandColor.selectStroke, lineWidth: 1)
            }
            .shadow(color: primary ? BrandColor.blue.opacity(configuration.isPressed ? 0 : 0.20) : .black.opacity(0.035), radius: primary ? 6 : 2, y: primary ? 3 : 1)
            .opacity(isEnabled ? 1 : 0.46)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func background(pressed: Bool) -> Color {
        if primary { return pressed ? BrandColor.blue.opacity(0.82) : BrandColor.blue }
        return pressed ? BrandColor.selectHover : BrandColor.surface
    }
}

private func statusIcon(for level: DependencyHealthLevel) -> TablerIconName {
    switch level {
    case .ready: .circleCheck
    case .warning: .infoCircle
    case .failed: .alertCircle
    case .checking: .loader2
    }
}

private func color(for level: DependencyHealthLevel) -> Color {
    switch level {
    case .ready: BrandColor.success
    case .warning: BrandColor.warning
    case .failed: .red
    case .checking: .secondary
    }
}
