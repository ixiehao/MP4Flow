#if NFP_LIBMPV_COMPATIBILITY
import NextFramePlayerKit
#endif
import AppKit
import AVFoundation
import AVKit
import MediaPlayback
import SwiftUI

@main
struct MP4FlowApp: App {
    @NSApplicationDelegateAdaptor(MP4FlowAppDelegate.self) private var appDelegate
    @StateObject private var store = ConverterStore(journal: .live)
    @StateObject private var updateChecker = UpdateChecker()
    @StateObject private var dependencyHealth = DependencyHealthMonitor()
    @State private var dependencyCheckRequested = false
    @AppStorage("appLanguage") private var appLanguageIdentifier = AppLanguage.followSystem

    var body: some Scene {
        let language = AppLanguage.resolve(appLanguageIdentifier)
        Window("MP4Flow", id: "main") {
            ContentView(
                store: store,
                updateChecker: updateChecker,
                dependencyHealth: dependencyHealth,
                appDelegate: appDelegate,
                dependencyCheckRequested: $dependencyCheckRequested
            )
                .frame(minWidth: 980, minHeight: 650)
                .environment(\.locale, language.locale)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(language.text("关于 MP4Flow")) {
                    appDelegate.showAboutPanel()
                }
            }
            CommandMenu(language.text("Language")) {
                Picker(selection: Binding(get: { appLanguageIdentifier }, set: { identifier in
                    appLanguageIdentifier = identifier
                    appDelegate.updateLanguage(AppLanguage.resolve(identifier))
                })) {
                    Text(verbatim: language.text("跟随系统")).tag(AppLanguage.followSystem)
                    ForEach(AppLanguage.allCases) { option in
                        Text(verbatim: option.displayName).tag(option.rawValue)
                    }
                } label: {
                    Text(verbatim: language.text("Language"))
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            CommandGroup(replacing: .help) {
                Button(L10n.text("MP4Flow 使用帮助")) {
                    appDelegate.showHelpPanel(updateChecker: updateChecker)
                }
                Divider()
                Button(L10n.text("检查更新…")) {
                    appDelegate.requestManualUpdateCheck?()
                }
                .disabled(updateChecker.isChecking)
                Button(L10n.text("检查依赖…")) {
                    dependencyCheckRequested = true
                    appDelegate.openMainWindow?()
                }
                #if NFP_LIBMPV_COMPATIBILITY
                Button(L10n.text("compat.engine.menu")) {
                    Task { @MainActor in
                        _ = await MP4FlowCompatibilityEngine.shared.prepare(language: L10n.language, showInstalledStatus: true)
                    }
                }
                #endif
                if let update = updateChecker.availableUpdate {
                    Button(L10n.format("发现新版本 v%@", update.version)) {
                        updateChecker.openDownloadPage()
                    }
                }
                Divider()
                Button(L10n.text("在 GitHub 查看项目")) { NSWorkspace.shared.open(ProjectLinks.repository) }
                Button(L10n.text("反馈问题或建议")) { NSWorkspace.shared.open(ProjectLinks.issues) }
            }
        }
        Settings {
            UpdateSettingsView(updateChecker: updateChecker)
                .id(appLanguageIdentifier)
                .environment(\.locale, language.locale)
        }
    }
}

enum ProjectLinks {
    static let repository = URL(string: "https://github.com/ixiehao/MP4Flow")!
    static let issues = URL(string: "https://github.com/ixiehao/MP4Flow/issues/new/choose")!
    static let developer = URL(string: "https://github.com/ixiehao")!

    static func website(for language: AppLanguage) -> URL {
        let root = "https://ixiehao.github.io/MP4Flow/"
        if language == .english { return URL(string: root)! }
        let route = language == .chinese ? "zh" : language.rawValue
        return URL(string: root + route + "/")!
    }
}

@MainActor
final class MP4FlowAppDelegate: NSObject, NSApplicationDelegate {
    var openMainWindow: (() -> Void)?
    var requestManualUpdateCheck: (() -> Void)?
    private var helpWindow: NSWindow?
    private var aboutWindow: AboutWindow?
    var prepareForTermination: (() async -> Void)?
    private var terminating = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !terminating else { return .terminateLater }
        terminating = true
        Task { @MainActor in
            await prepareForTermination?()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { restoreMainWindow(in: sender) }
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if let application = notification.object as? NSApplication { restoreMainWindow(in: application) }
    }

    private func restoreMainWindow(in application: NSApplication) {
        guard !application.windows.contains(where: { $0.isVisible }) else { return }
        if let window = application.windows.first(where: { $0.canBecomeKey }) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        application.activate(ignoringOtherApps: true)
    }

    func showAboutPanel() {
        let language = L10n.language
        let window = aboutWindow ?? AboutWindow(language: language)
        aboutWindow = window
        window.update(language: language)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func updateLanguage(_ language: AppLanguage) {
        aboutWindow?.update(language: language)
        helpWindow?.title = language.text("MP4Flow 使用帮助")
        MenuBarLocalization.shared.update(language: language)
    }

    func showHelpPanel(updateChecker: UpdateChecker) {
        let window: NSWindow
        if let existingWindow = helpWindow {
            window = existingWindow
        } else {
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 500),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.center()
            helpWindow = window
        }
        window.title = L10n.text("MP4Flow 使用帮助")
        window.contentView = NSHostingView(rootView: HelpPanel(updateChecker: updateChecker))
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

private struct HelpStep: View {
    let index: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Text(index)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(BrandColor.blue)
                .frame(width: 24, height: 24)
                .background(BrandColor.blue.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(BrandColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct HelpPanel: View {
    @ObservedObject var updateChecker: UpdateChecker
    @AppStorage("appLanguage") private var appLanguageIdentifier = AppLanguage.followSystem

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("MP4Flow 使用帮助"))
                        .font(.system(size: 18, weight: .bold))
                    Text(L10n.text("三步完成本地视频转换。"))
                        .font(.system(size: 12))
                        .foregroundStyle(BrandColor.textSecondary)
                }
            }
            Divider()

            if let update = updateChecker.availableUpdate {
                HStack(spacing: 10) {
                    Mark(kind: .bolt, color: BrandColor.blue).frame(width: 16, height: 16)
                    Text(L10n.format("发现新版本 v%@", update.version))
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button { updateChecker.openDownloadPage() } label: {
                        HStack(spacing: 5) {
                            TablerIcon(name: .download, color: .white).frame(width: 13, height: 13)
                            Text(L10n.text("下载更新"))
                        }
                    }
                    .buttonStyle(AppActionButtonStyle(primary: true, minWidth: 86, height: 32))
                }
                .padding(10)
                .background(BrandColor.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Divider()
            }

            VStack(alignment: .leading, spacing: 14) {
                HelpStep(index: "1", title: L10n.text("添加视频"), detail: L10n.text("点击「添加视频」或将文件拖入窗口。"))
                HelpStep(index: "2", title: L10n.text("选择转换方式"), detail: L10n.text("选择预设、画质、分辨率与输出位置。"))
                HelpStep(index: "3", title: L10n.text("开始转换"), detail: L10n.text("确认队列后点击「开始转换」，完成后可在访达中打开文件。"))
            }

            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("遇到问题？"))
                    .font(.system(size: 13, weight: .semibold))
                Text(L10n.text("请确认已安装 FFmpeg；智能增强需要 Apple 芯片与 macOS 27+。不支持的素材可先用「智能转换」生成新文件后重试。"))
                    .font(.system(size: 12))
                    .foregroundStyle(BrandColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(L10n.text("所有转换均在本机完成。更新检查只读取 GitHub 公开版本信息，不上传视频或使用数据。"))
                .font(.system(size: 11))
                .foregroundStyle(BrandColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button { NSWorkspace.shared.open(ProjectLinks.repository) } label: {
                    HStack(spacing: 5) {
                        TablerIcon(name: .externalLink, color: BrandColor.textPrimary).frame(width: 13, height: 13)
                        Text(L10n.text("在 GitHub 查看项目"))
                    }
                }
                .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 126, height: 32))
                Button { NSWorkspace.shared.open(ProjectLinks.issues) } label: {
                    HStack(spacing: 5) {
                        TablerIcon(name: .externalLink, color: BrandColor.textPrimary).frame(width: 13, height: 13)
                        Text(L10n.text("反馈问题或建议"))
                    }
                }
                .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 126, height: 32))
            }
        }
        .padding(24)
        .frame(width: 520)
        .id(appLanguageIdentifier)
        .environment(\.locale, (AppLanguage.resolve(appLanguageIdentifier)).locale)
    }
}

private struct UpdateSettingsView: View {
    @ObservedObject var updateChecker: UpdateChecker
    @AppStorage(UpdateCheckSchedule.automaticChecksEnabledKey) private var automaticallyCheckForUpdates = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 11) {
                TablerIcon(name: .download, color: BrandColor.blue)
                    .frame(width: 20, height: 20)
                    .padding(8)
                    .background(BrandColor.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("更新设置"))
                        .font(.system(size: 17, weight: .bold))
                    Text(L10n.text("更新不会自动下载或安装。"))
                        .font(.system(size: 12))
                        .foregroundStyle(BrandColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Toggle(L10n.text("自动检查更新"), isOn: $automaticallyCheckForUpdates)
                .toggleStyle(.switch)

            Text(automaticallyCheckForUpdates
                 ? L10n.text("每次启动约 60 秒后自动检查一次；不会自动下载或安装。")
                 : L10n.text("自动检查已关闭。你仍可随时通过“帮助 > 检查更新”手动检查。"))
                .font(.system(size: 12))
                .foregroundStyle(BrandColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack(spacing: 8) {
                TablerIcon(name: updateChecker.isChecking ? .loader2 : .infoCircle, color: BrandColor.textSecondary)
                    .frame(width: 14, height: 14)
                Text(updateChecker.isChecking ? L10n.text("正在检查更新…") : (updateChecker.lastCheckFailed ? L10n.text("上次未能检查更新，可手动重试。") : L10n.text("更新检查只读取 GitHub 公开发布信息，不上传视频或使用数据。")))
                    .font(.system(size: 12))
                    .foregroundStyle(BrandColor.textSecondary)
            }
        }
        .padding(24)
        .frame(width: 460, alignment: .leading)
        .navigationTitle(L10n.text("更新设置"))
    }
}

private struct UpdateAvailableBanner: View {
    @ObservedObject var updateChecker: UpdateChecker
    @AppStorage("appLanguage") private var appLanguageIdentifier = AppLanguage.followSystem

    var body: some View {
        if let update = updateChecker.availableUpdate, updateChecker.shouldShowUpdateBanner {
            let language = AppLanguage.resolve(appLanguageIdentifier)
            HStack(spacing: 12) {
                TablerIcon(name: .download, color: BrandColor.blue)
                    .frame(width: 18, height: 18)
                    .padding(7)
                    .background(BrandColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.format("发现新版本 v%@", arguments: [update.version]))
                        .font(.system(size: 13, weight: .semibold))
                    Text(language.text("可在 GitHub Release 查看更新说明并下载。"))
                        .font(.system(size: 11))
                        .foregroundStyle(BrandColor.textSecondary)
                }
                Spacer(minLength: 12)
                Button(language.text("查看更新与下载")) {
                    updateChecker.openDownloadPage()
                }
                .buttonStyle(AppActionButtonStyle(primary: true, minWidth: 126, height: 32))
                Button(language.text("暂不提醒此版本")) {
                    updateChecker.dismissAvailableUpdateBanner()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(BrandColor.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(BrandColor.blue.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BrandColor.blue.opacity(0.22), lineWidth: 1) }
        }
    }
}

struct ContentView: View {
    @ObservedObject var store: ConverterStore
    @ObservedObject var updateChecker: UpdateChecker
    @ObservedObject var dependencyHealth: DependencyHealthMonitor
    let appDelegate: MP4FlowAppDelegate
    @Binding var dependencyCheckRequested: Bool
    @Environment(\.openWindow) private var openWindow
    @State private var isDropTargeted = false
    @State private var showDependencyHealth = false
    @State private var conversionRequestedFromHealth = false
    @State private var showUpdateNotice = false
    @State private var showProcessingPolicy = false
    @State private var updateNoticeMessage = ""
    @State private var updateDownloadURL: URL?
    @State private var clipItem: ConversionItem?
    @State private var cropItem: ConversionItem?
    @State private var exportItem: ConversionItem?
    @AppStorage("appLanguage") private var appLanguageIdentifier = AppLanguage.followSystem
    private let configurationControlHeight: CGFloat = 40
    private let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"

    var body: some View {
        VStack(spacing: 0) {
            header
            UpdateAvailableBanner(updateChecker: updateChecker)
                .padding(.bottom, updateChecker.shouldShowUpdateBanner ? 12 : 0)
            configuration
            if let notice = store.recoveryNotice {
                HStack(spacing: 10) {
                    TablerIcon(name: .alertCircle, color: notice.isError ? BrandColor.warning : BrandColor.blue)
                        .frame(width: 16, height: 16)
                    Text(notice.message).font(AppFont.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if !store.isRestoringQueue {
                        Button(L10n.text("完成")) { store.recoveryNotice = nil }
                            .buttonStyle(.plain).foregroundStyle(BrandColor.blue)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(notice.isError ? BrandColor.warningBackground : BrandColor.selectHover, in: RoundedRectangle(cornerRadius: 10))
                .padding(.bottom, 12)
            }
            queue
            footer
        }
        .padding(.horizontal, 24)
        // Draw into the hidden title bar, leaving a compact 34 pt clearance for
        // macOS window controls instead of a second, empty title-bar band.
        .padding(.top, 34)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BrandColor.canvas)
        .ignoresSafeArea(.container, edges: .top)
        .font(AppFont.body)
        .onAppear {
            MenuBarLocalization.shared.install(language: AppLanguage.resolve(appLanguageIdentifier))
            appDelegate.openMainWindow = { openWindow(id: "main") }
            appDelegate.requestManualUpdateCheck = checkForUpdates
            appDelegate.prepareForTermination = { await store.prepareForTermination() }
            Task { _ = await updateChecker.checkAfterStartupDelay() }
            if dependencyCheckRequested {
                handleDependencyCheckRequest()
            } else {
                refreshDependencyHealth()
            }
        }
        .onChange(of: dependencyCheckRequested) { if $0 { handleDependencyCheckRequest() } }
        .onChange(of: store.outputDirectory) { _ in refreshDependencyHealth() }
        .onChange(of: store.items.count) { _ in refreshDependencyHealth() }
        .onChange(of: store.hasWaiting) { if !$0 { conversionRequestedFromHealth = false } }
        .onChange(of: store.preset) { preset in
            if preset == .smartEnhanceUpscale {
                store.reconcileSmartEnhanceTarget()
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: store.acceptDrop)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(BrandColor.blue, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    .padding(10)
                    .allowsHitTesting(false)
            }
        }
        .alert(L10n.text("转换组件不可用"), isPresented: $store.showFFmpegSetup) {
            Button(L10n.text("环境体检"), action: openDependencyHealth)
            Button(L10n.text("稍后再说"), role: .cancel) {}
        } message: {
            Text(L10n.text("打开「环境体检」，安装或修复 FFmpeg 和 ffprobe。"))
        }
        .alert(L10n.text("检查更新"), isPresented: $showUpdateNotice) {
            if updateDownloadURL != nil {
                Button(L10n.text("下载更新")) { updateChecker.openDownloadPage() }
            }
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(updateNoticeMessage)
        }
        .alert(L10n.text(store.mergeOutput == nil ? "无法无损合并" : "合并完成"), isPresented: $store.showMergeNotice) {
            if store.mergeOutput != nil {
                Button(L10n.text("在访达中显示")) { store.revealMergeOutput() }
            }
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(store.mergeNotice)
        }
        .alert(L10n.text("兼容合并，需重新编码"), isPresented: $store.showCompatibleMergePrompt) {
            Button(L10n.text("取消"), role: .cancel) { store.cancelCompatibleMerge() }
            Button(L10n.text("开始兼容合并")) { store.startCompatibleMerge() }
        } message: {
            Text(L10n.text("这些片段暂不适合直接拼接。建议先做统一规格的转码，再合并。\n\n也可选择「开始兼容合并」，自动统一规格后合并。以最大分辨率为目标，等比例缩放并居中补边，输出 H.264 + AAC MP4。"))
        }
        .sheet(item: $exportItem) { item in
            ExportSettingsView(store: store, item: item)
        }
        .sheet(item: $clipItem) { item in
            TrimEditor(source: item.source, initialRange: item.singleExportRange, initialSegments: item.segmentedClip) { trim, segments in
                if let segments { store.scheduleSegments(item, selection: segments) }
                else if let trim { store.scheduleTrim(item, start: trim.start, end: trim.end) }
                store.saveQueueNow()
            }
        }
        .sheet(item: $cropItem) { item in
            FrameEditor(source: item.source, initialCrop: item.crop, initialAspectRatio: item.aspectRatio, initialImageAdjustment: item.imageAdjustment, rotation: item.rotation) { crop, aspectRatio, adjustment in
                store.scheduleFrameEdits(item, crop: crop, aspectRatio: aspectRatio, imageAdjustment: adjustment)
            }
        }
    }

    private func checkForUpdates() {
        guard !updateChecker.isChecking else { return }
        Task { @MainActor in
            let result = await updateChecker.checkForUpdate()
            switch result {
            case .available(let update):
                updateNoticeMessage = L10n.format("发现新版本 v%@，可前往 GitHub 下载。", update.version)
                updateDownloadURL = update.downloadURL
            case .upToDate:
                updateNoticeMessage = L10n.format("MP4Flow 已是最新版本（v%@）。", appVersion)
                updateDownloadURL = nil
            case .failed:
                updateNoticeMessage = L10n.text("暂时无法检查更新。请确认网络连接，或稍后重试。")
                updateDownloadURL = nil
            case .checking:
                return
            }
            showUpdateNotice = true
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().interpolation(.high).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("MP4Flow").font(AppFont.brand)
                    Text(L10n.text("视频转 MP4")).font(AppFont.subtitle).foregroundStyle(BrandColor.textSecondary)
                }
                HStack(spacing: 6) {
                    Mark(kind: .shield, color: BrandColor.textSecondary).frame(width: 16, height: 16)
                    Text(L10n.text("本地处理，保护隐私")).font(AppFont.privacy).foregroundStyle(BrandColor.textSecondary)
                        .lineLimit(1)
                }
            }
            .lineLimit(1)
            .padding(.leading, 16)
            // Language switching lives in the menu bar. Give the header's
            // remaining width to the localized title and privacy subtitle.
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            .padding(.trailing, 24)
            dependencyHealthGuide
                .frame(width: 280)
                .padding(.trailing, 16)
            Button { store.chooseFiles() } label: {
                HStack(spacing: 7) {
                    Mark(kind: .plus, color: .white).frame(width: 14, height: 14)
                    Text(L10n.text("添加视频")).font(AppFont.medium)
                }
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .disabled(store.isBusy)
        }
        .frame(height: 84)
        .padding(.horizontal, 8)
    }

    private var configuration: some View {
        GeometryReader { geometry in
            // Four fixed proportions preserve the design's hierarchy from compact
            // windows through the recommended 1440 pt layout.
            let usableWidth = max(0, geometry.size.width - 87)
            HStack(alignment: .top, spacing: 0) {
                configurationColumn(title: "转换预设", mark: .film, width: usableWidth * 0.31) {
                    MP4FlowMenuPicker(
                        selection: $store.preset,
                        options: ConversionPreset.menuOrder.map {
                            ConfigurationOption(
                                value: $0,
                                title: $0.title,
                                section: $0.menuSection,
                                isAvailable: $0 != .smartEnhanceUpscale || SmartEnhanceAvailability.isSupported
                            )
                        },
                        isEnabled: !store.isBusy,
                        menuWidth: usableWidth * 0.31
                    )
                    .frame(maxWidth: .infinity).frame(height: configurationControlHeight)
                    configurationHint(store.preset.detail)
                }
                configurationDivider
                configurationColumn(title: "画质大小", mark: .hardDrive, width: usableWidth * 0.26) {
                    QualitySegmentedControl(selection: $store.quality, isEnabled: !store.isBusy && !store.usesFixedQuality)
                        .frame(height: configurationControlHeight)
                    configurationHint(store.qualityDescription)
                }
                configurationDivider
                configurationColumn(title: "分辨率", mark: .resolution, width: usableWidth * 0.19) {
                    if store.preset == .smartEnhanceUpscale {
                        if store.smartEnhanceTargets.isEmpty {
                            MP4FlowMenuTrigger(title: L10n.text("添加视频"), isEnabled: false, isHovering: false)
                                .frame(maxWidth: .infinity).frame(height: configurationControlHeight)
                        } else {
                            MP4FlowMenuPicker(
                                selection: $store.smartEnhanceTarget,
                                options: store.smartEnhanceTargets.map { ConfigurationOption(value: $0, title: $0.title) },
                                isEnabled: !store.isBusy,
                                menuWidth: usableWidth * 0.19
                            )
                            .frame(maxWidth: .infinity).frame(height: configurationControlHeight)
                        }
                        configurationHint(store.smartEnhanceTargets.isEmpty ? L10n.text("添加视频后显示可选分辨率。") : L10n.text("最高增强 2 倍。"))
                    } else {
                        MP4FlowMenuPicker(
                            selection: $store.outputResolution,
                            options: OutputResolution.allCases.map { ConfigurationOption(value: $0, title: $0.title) },
                            isEnabled: !store.isBusy,
                            menuWidth: usableWidth * 0.19
                        )
                        .frame(maxWidth: .infinity).frame(height: configurationControlHeight)
                        configurationHint(store.outputResolution.detail)
                    }
                }
                configurationDivider
                configurationColumn(title: "输出位置", mark: .folder, width: usableWidth * 0.24) {
                    OutputLocationMenuPicker(
                        outputDirectory: $store.outputDirectory,
                        isEnabled: !store.isBusy,
                        chooseDirectory: store.chooseOutputDirectory,
                        menuWidth: usableWidth * 0.24
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: configurationControlHeight)
                    configurationHint(L10n.text(store.outputDirectory == nil ? "默认输出至源文件夹" : "已选择自定义输出文件夹"))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 116)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(height: 148)
        .background(BrandColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BrandColor.stroke, lineWidth: 1) }
    }

    private var configurationDivider: some View {
        Rectangle().fill(BrandColor.stroke).frame(width: 1, height: 106).padding(.horizontal, 14)
    }

    private func configurationHint(_ text: String) -> some View {
        Text(text)
            .font(AppFont.caption)
            .foregroundStyle(BrandColor.textSecondary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .help(text)
    }

    private func configurationColumn<Content: View>(title: String, mark: MarkKind, width: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Mark(kind: mark, color: BrandColor.blue)
                    .frame(width: 18, height: 18)
                    .padding(5)
                    .background(BrandColor.blue.opacity(0.085), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(L10n.text(title)).font(AppFont.section).lineLimit(1)
            }
            content()
        }
        .frame(width: width, alignment: .topLeading)
    }

    private var dependencyHealthGuide: some View {
        DependencyHealthStatusBar(
            monitor: dependencyHealth,
            refresh: { refreshDependencyHealth(forceToolCheck: true) },
            openDetails: openDependencyHealth,
            openHomebrewWebsite: store.openHomebrewWebsite,
            startConversion: conversionRequestedFromHealth && store.hasWaiting && !store.isBusy
                ? { startAfterDependencyCheck() } : nil,
            isShowingDetails: $showDependencyHealth
        )
    }

    private func handleDependencyCheckRequest() {
        guard dependencyCheckRequested else { return }
        dependencyCheckRequested = false
        openDependencyHealth()
    }

    private func openDependencyHealth() {
        if !dependencyHealth.isInstalling { refreshDependencyHealth(forceToolCheck: true) }
        showDependencyHealth = true
    }

    private func openDependencyRepairForConversion() {
        conversionRequestedFromHealth = true
        if !dependencyHealth.isChecking { openDependencyHealth() }
        else { showDependencyHealth = true }
    }

    private func startConversion() {
        if !dependencyHealth.hasVerifiedTools {
            openDependencyRepairForConversion()
        } else if store.start() {
            conversionRequestedFromHealth = false
        } else if store.showFFmpegSetup {
            store.showFFmpegSetup = false
            openDependencyRepairForConversion()
        }
    }

    private func startAfterDependencyCheck() -> Bool {
        guard dependencyHealth.canContinueConversion else { return false }
        let started = store.start()
        if started {
            conversionRequestedFromHealth = false
        } else if store.showFFmpegSetup {
            store.showFFmpegSetup = false
            refreshDependencyHealth(forceToolCheck: true)
        }
        return started
    }

    private func refreshDependencyHealth(forceToolCheck: Bool = false) {
        dependencyHealth.refresh(
            outputDirectory: store.outputDirectory,
            sourceDirectories: store.items.map(\.source),
            forceToolCheck: forceToolCheck
        )
    }

    private var queue: some View {
        Group {
            if store.items.isEmpty {
                emptyQueue
            } else {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(L10n.format("转换队列（%d）", store.items.count)).font(AppFont.section)
                            Spacer()
                            Button { showProcessingPolicy.toggle() } label: {
                                HStack(spacing: 4) {
                                    TablerIcon(name: .infoCircle, color: BrandColor.textSecondary).frame(width: 12, height: 12)
                                    Text(L10n.text("处理策略")).font(AppFont.caption)
                                }
                                .foregroundStyle(BrandColor.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.text("处理策略"))
                            .popover(isPresented: $showProcessingPolicy, arrowEdge: .bottom) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(L10n.text("处理策略")).font(AppFont.section)
                                    Text(L10n.text("智能转换优先直封装。默认保留全部音轨；音轨、字幕以及元数据与章节可在导出设置中选择。仅输出第一路实际视频，HDR 转码会提示。"))
                                        .font(AppFont.body)
                                        .fixedSize(horizontal: false, vertical: true)
                                    HStack {
                                        Spacer()
                                        Button(L10n.text("知道了")) { showProcessingPolicy = false }
                                            .buttonStyle(.plain)
                                            .foregroundStyle(BrandColor.blue)
                                    }
                                }
                                .padding(16)
                                .frame(width: 340)
                            }
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    Divider().overlay(BrandColor.stroke)
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(store.items) { item in
                                QueueRow(
                                    item: item,
                                    reveal: { store.reveal(item) },
                                    remove: { store.remove(item) },
                                    canRemove: store.canRemove(item),
                                    edit: { clipItem = item },
                                    canEdit: !store.isBusy,
                                    crop: { cropItem = item },
                                    exportSettings: { exportItem = item },
                                    rotate: { store.scheduleRotation(item, rotation: $0) },
                                    mergeModeTitle: store.mergeModeTitle,
                                    isCancelling: store.isCancelling,
                                    isMergeVerifying: store.isVerifyingMerge
                                )
                                .id("\(item.id.uuidString)-\(appLanguageIdentifier)")
                                if item.id != store.items.last?.id {
                                    Divider().overlay(BrandColor.stroke)
                                }
                            }
                        }
                    }
                    // Removing offscreen rows can leave LazyVStack's cached
                    // height and scroll offset beyond the remaining content.
                    // Recreate only the viewport when queue membership changes;
                    // progress updates keep the same identity and scroll position.
                    .id(store.items.map(\.id))
                    .scrollIndicators(.visible)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(BrandColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(BrandColor.stroke, lineWidth: 1) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 14)
    }

    private var emptyQueue: some View {
        VStack(spacing: 10) {
            Mark(kind: .film, color: BrandColor.icon).frame(width: 40, height: 40)
            Text(L10n.text("拖入视频文件")).font(AppFont.headline)
            Text(L10n.text("支持 AVI、WMV、MKV、RMVB 及常见视频格式")).font(AppFont.body).foregroundStyle(BrandColor.textSecondary)
            Button { store.chooseFiles() } label: {
                HStack(spacing: 7) { Mark(kind: .plus, color: .white).frame(width: 14, height: 14); Text(L10n.text("添加视频")).font(AppFont.medium) }
            }
            .buttonStyle(AppActionButtonStyle(primary: true, minWidth: 132, height: 38))
        }
        .frame(maxWidth: .infinity, minHeight: 220)
    }

    private var footer: some View {
        // A single shared row keeps status, version and actions aligned in every
        // language. The summary yields space to the actions instead of moving up.
        HStack(spacing: 14) {
            footerSummary
            footerActions
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .frame(minHeight: 58)
    }

    private var footerSummary: some View {
            VStack(alignment: .leading, spacing: 7) {
                Text(footerStatus)
                    .font(AppFont.captionMedium)
                    .foregroundStyle(BrandColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(footerStatus)
                if store.isRunning, let progress = store.overallProgress {
                    ProgressView(value: progress).tint(BrandColor.blue).frame(maxWidth: .infinity)
                } else if store.isRunning {
                    ProgressView().frame(maxWidth: .infinity, alignment: .leading)
                } else if store.isMerging, let progress = store.mergeProgress {
                    ProgressView(value: progress).tint(BrandColor.blue).frame(maxWidth: .infinity)
                } else if store.isMerging {
                    ProgressView().frame(maxWidth: .infinity, alignment: .leading)
                }
                if !store.isBusy {
                    HStack(spacing: 7) {
                        Text("v\(appVersion)")
                        if let update = updateChecker.availableUpdate, updateChecker.shouldShowUpdateBanner {
                            Text("·").foregroundStyle(BrandColor.textSecondary.opacity(0.65))
                            Button(L10n.format("发现新版本 v%@", update.version)) { updateChecker.openDownloadPage() }
                                .buttonStyle(.plain)
                                .foregroundStyle(BrandColor.blue)
                                .accessibilityLabel(L10n.format("发现新版本 v%@", update.version))
                        }
                    }
                    .font(AppFont.caption)
                    .foregroundStyle(BrandColor.textSecondary)
                    .lineLimit(1)
                }
            }
            .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(-1)
    }

    private var footerActions: some View {
        HStack(spacing: 10) {
            Button(L10n.text("清空列表")) { store.clearQueue() }
                .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 96, height: 36, horizontalPadding: 10))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(store.isBusy || store.items.isEmpty)
            Button(L10n.format("清理已完成（%d）", completedCount)) { store.clearCompleted() }
                .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 124, height: 36, horizontalPadding: 10))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(!store.hasCompleted)
            Button(L10n.text("重排失败项")) { store.retryIncomplete() }
                .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 108, height: 36, horizontalPadding: 10))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(store.isBusy || !store.hasIncomplete)
            Button(L10n.format("合并（%d）", store.mergeDisplayCount)) { store.mergeWaitingItems() }
                .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 96, height: 36, horizontalPadding: 10))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(!store.canMerge)
            if store.isBusy {
                Button(L10n.text(store.isCancelling ? "正在取消…" : "取消任务")) { store.cancel() }
                    .buttonStyle(AppActionButtonStyle(primary: false, minWidth: 96, height: 36, horizontalPadding: 10))
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(store.isCancelling || store.isRestoringQueue)
            } else {
                Button(L10n.text(store.isMerging ? "正在合并" : "开始转换"), action: startConversion)
                    .buttonStyle(AppActionButtonStyle(primary: true, minWidth: 112, height: 36, horizontalPadding: 10))
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(store.isBusy || !store.hasWaiting)
            }
        }
    }

    private var completedCount: Int { store.items.reduce(into: 0) { if case .complete = $1.state { $0 += 1 } } }
    private var footerStatus: String {
        if store.isCancelling { return L10n.text("正在停止转换并清理临时文件") }
        if store.isMerging {
            if store.isVerifyingMerge { return L10n.text("正在验证输出") }
            if let progress = store.mergeProgress { return L10n.format("正在%@ %d 个片段 · %d%%", store.mergeModeTitle, store.mergeDisplayCount, Int(progress * 100)) }
            return L10n.text("正在检查片段兼容性")
        }
        guard store.isRunning else {
            if store.items.isEmpty { return L10n.text("准备就绪") }
            if store.hasWaiting { return L10n.format("已添加 %d 个视频", store.items.count) }
            let failures = store.items.filter { if case .failed = $0.state { return true }; return false }.count
            let cancelled = store.items.filter { if case .cancelled = $0.state { return true }; return false }.count
            if failures > 0 || cancelled > 0 {
                return L10n.format("完成 %d · 失败 %d · 取消 %d", completedCount, failures, cancelled)
            }
            if completedCount == store.items.count { return L10n.text("转换完成") }
            return L10n.format("已添加 %d 个视频", store.items.count)
        }
        let phase = store.items.first { if case .running = $0.state { return true }; return false }?.phase?.title ?? L10n.text("正在转换")
        let stage = store.overallProgress.map { L10n.format("%@ · %d%%", phase, Int($0 * 100)) } ?? phase
        return [stage, store.activeBatchProgressLabel].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct PrimaryActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minWidth: 132, minHeight: 36)
            .background(
                isEnabled
                    ? (configuration.isPressed
                        ? AnyShapeStyle(BrandColor.bluePressed)
                        : AnyShapeStyle(LinearGradient(colors: [BrandColor.blue, BrandColor.blue.opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    : AnyShapeStyle(BrandColor.blueDisabled),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 1) }
            .shadow(color: isEnabled ? BrandColor.blue.opacity(configuration.isPressed ? 0.08 : 0.24) : .clear, radius: 7, y: 3)
            .opacity(isEnabled ? 1 : 0.76)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Shared action style for the footer and empty state. It removes AppKit's
/// inconsistent button chrome while keeping clear primary/secondary hierarchy.
struct AppActionButtonStyle: ButtonStyle {
    let primary: Bool
    let minWidth: CGFloat
    let height: CGFloat
    var horizontalPadding: CGFloat = 14
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.medium)
            .foregroundStyle(primary ? Color.white : (isEnabled ? BrandColor.textPrimary : BrandColor.textSecondary))
            .lineLimit(1)
            .padding(.horizontal, horizontalPadding)
            .frame(minWidth: minWidth, minHeight: height)
            .background(background(isPressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(primary ? Color.white.opacity(0.23) : BrandColor.selectStroke, lineWidth: 1)
            }
            .shadow(color: primary && isEnabled ? BrandColor.blue.opacity(configuration.isPressed ? 0.08 : 0.22) : .black.opacity(configuration.isPressed ? 0 : 0.035), radius: primary ? 7 : 2, y: primary ? 3 : 1)
            .opacity(isEnabled ? 1 : 0.48)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func background(isPressed: Bool) -> AnyShapeStyle {
        if primary {
            if isPressed { return AnyShapeStyle(BrandColor.bluePressed) }
            return AnyShapeStyle(LinearGradient(colors: [BrandColor.blue, BrandColor.blue.opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        return AnyShapeStyle(isPressed ? BrandColor.selectHover : BrandColor.surface)
    }
}

private struct ConfigurationOption<Value: Hashable> {
    let value: Value
    let title: String
    let section: String?
    let isAvailable: Bool

    init(value: Value, title: String, section: String? = nil, isAvailable: Bool = true) {
        self.value = value
        self.title = title
        self.section = section
        self.isAvailable = isAvailable
    }
}

/// Equal-width segments and concise labels keep all languages on one line
/// without reducing the shared, readable caption size.
private struct QualitySegmentedControl: View {
    @Binding var selection: ConversionQuality
    let isEnabled: Bool

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ConversionQuality.allCases) { quality in
                Button {
                    selection = quality
                } label: {
                    Text(quality.title)
                        .font(AppFont.captionMedium)
                        .lineLimit(1)
                        .foregroundStyle(selection == quality ? BrandColor.textPrimary : BrandColor.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(selection == quality ? BrandColor.surface : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(selection == quality ? BrandColor.selectStroke : .clear, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled)
            }
        }
        .padding(3)
        .background(BrandColor.selectSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BrandColor.selectStroke, lineWidth: 1) }
        .opacity(isEnabled ? 1 : 0.55)
    }
}

/// A single self-drawn trigger keeps every menu visually consistent while
/// retaining native menu, keyboard, and accessibility behavior.
private struct MP4FlowMenuPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [ConfigurationOption<Value>]
    let isEnabled: Bool
    let menuWidth: CGFloat
    @State private var isHovering = false
    @State private var isPresented = false

    private var selectedTitle: String { options.first(where: { $0.value == selection })?.title ?? "—" }

    var body: some View {
        Button { isPresented = true } label: {
            MP4FlowMenuTrigger(title: selectedTitle, isEnabled: isEnabled, isHovering: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(spacing: 2) {
                ForEach(Array(options.enumerated()), id: \.element.value) { index, option in
                    if shouldShowSection(for: option, at: index) {
                        Text(option.section ?? "")
                            .font(AppFont.caption)
                            .foregroundStyle(BrandColor.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.top, index == 0 ? 2 : 8)
                            .padding(.bottom, 2)
                    }
                    MP4FlowMenuRow(title: option.title, isSelected: option.value == selection, isEnabled: option.isAvailable) {
                        selection = option.value
                        isPresented = false
                    }
                }
            }
            .padding(6)
            .frame(width: max(menuWidth, 320))
            .background(BrandColor.surface)
        }
        .accessibilityLabel(L10n.text("配置选项"))
        .accessibilityValue(selectedTitle)
    }

    private func shouldShowSection(for option: ConfigurationOption<Value>, at index: Int) -> Bool {
        guard option.section != nil else { return false }
        return index == 0 || options[index - 1].section != option.section
    }
}

private struct OutputLocationMenuPicker: View {
    @Binding var outputDirectory: URL?
    let isEnabled: Bool
    let chooseDirectory: () -> Void
    let menuWidth: CGFloat
    @State private var isHovering = false
    @State private var isPresented = false

    private var title: String { outputDirectory?.lastPathComponent ?? L10n.text("原视频所在文件夹") }

    var body: some View {
        Button { isPresented = true } label: {
            MP4FlowMenuTrigger(title: title, isEnabled: isEnabled, isHovering: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(spacing: 2) {
                MP4FlowMenuRow(title: L10n.text("原视频所在文件夹"), isSelected: outputDirectory == nil) {
                    outputDirectory = nil
                    isPresented = false
                }
                if let directory = outputDirectory {
                    Text(L10n.format("当前：%@", directory.lastPathComponent))
                        .font(AppFont.caption).foregroundStyle(BrandColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                }
                Divider().padding(.vertical, 4)
                MP4FlowMenuRow(title: L10n.text("选择其他文件夹"), isSelected: false) {
                    isPresented = false
                    chooseDirectory()
                }
            }
            .padding(6)
            .frame(width: max(menuWidth, 320))
            .background(BrandColor.surface)
        }
        .accessibilityLabel(L10n.text("输出位置"))
        .accessibilityValue(title)
    }
}

private struct MP4FlowMenuRow: View {
    let title: String
    let isSelected: Bool
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(isSelected ? "✓" : " ")
                    .font(AppFont.medium).foregroundStyle(BrandColor.blue)
                    .frame(width: 12)
                Text(L10n.text(title)).font(AppFont.medium).foregroundStyle(BrandColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 32)
            .background(isSelected ? BrandColor.selectHover : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .frame(maxWidth: .infinity)
    }
}

private struct MP4FlowMenuTrigger: View {
    let title: String
    let isEnabled: Bool
    let isHovering: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(AppFont.medium)
                .foregroundStyle(isEnabled ? BrandColor.textPrimary : BrandColor.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            Mark(kind: .chevron, color: isEnabled ? BrandColor.icon : BrandColor.textSecondary)
                .frame(width: 16, height: 16)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(isHovering && isEnabled ? BrandColor.selectHover : BrandColor.selectSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(isHovering && isEnabled ? BrandColor.selectHoverStroke : BrandColor.selectStroke, lineWidth: 1) }
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .help(title)
    }
}

private struct QueueRow: View {
    @State private var showMediaDetails = false
    let item: ConversionItem
    let reveal: () -> Void
    let remove: () -> Void
    let canRemove: Bool
    let edit: () -> Void
    let canEdit: Bool
    let crop: () -> Void
    let exportSettings: () -> Void
    let rotate: (VideoRotation?) -> Void
    let mergeModeTitle: String
    let isCancelling: Bool
    let isMergeVerifying: Bool

    var body: some View {
        HStack(spacing: 10) {
            SourceThumbnail(extensionName: item.source.pathExtension, thumbnail: item.presentation?.thumbnail)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.source.lastPathComponent).font(AppFont.rowTitle)
                    .fixedSize(horizontal: false, vertical: true)
                QueueMediaFacts(presentation: item.presentation)
                if !item.exportOptions.isDefault {
                    Text(item.exportOptions.summary).font(AppFont.caption).foregroundStyle(BrandColor.blue)
                        .fixedSize(horizontal: false, vertical: true).help(item.exportOptions.summary)
                }
            }
            .frame(minWidth: 190, maxWidth: 360, alignment: .leading)
            Text(item.source.pathExtension.uppercased()).font(AppFont.tag).foregroundStyle(BrandColor.textSecondary)
                .padding(.horizontal, 9).padding(.vertical, 4).background(BrandColor.tag, in: Capsule())
                .frame(width: 58, alignment: .leading)
            Spacer(minLength: 12)
            stateView
                .frame(minWidth: 260, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            HStack(spacing: 7) {
                QueueActionButton(mark: .scissors, title: "剪辑", isDisabled: !canEdit, action: edit)
                QueueActionButton(mark: .edit, title: "画面编辑", isDisabled: !canEdit, action: crop)
                QueueRotationMenu(current: item.rotation, isDisabled: !canEdit, select: rotate)
                QueueActionButton(mark: .exportSettings, title: "导出设置", isDisabled: !canEdit, action: exportSettings)
                QueueActionButton(mark: .folder, title: "打开文件夹", action: reveal)
                QueueActionButton(mark: .trash, title: "从队列移除", isDisabled: !canRemove, action: remove)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(rowBackground)
    }

    @ViewBuilder private var stateView: some View {
        switch item.state {
        case .complete:
            HStack(alignment: .top, spacing: 9) {
                StatusMark(state: item.state)
                    .frame(height: 24)
                VStack(alignment: .leading, spacing: 2) {
                    QueueResultHeader(outputFileSize: item.outputFileSize, notice: item.mediaHandling, showsDetails: $showMediaDetails)
                    mediaNotice(includesDetails: false)
                }
            }
        case .running(let progress):
            HStack(spacing: 9) {
                StatusMark(state: item.state)
                VStack(alignment: .leading, spacing: 5) {
                    Text(runningTitle(progress))
                        .font(AppFont.rowTitle)
                        .foregroundStyle(BrandColor.blue)
                    if isCancelling || item.phase == .verifying { ProgressView().frame(width: 150, alignment: .leading) }
                    else if let progress { ProgressView(value: progress).tint(BrandColor.blue).frame(width: 150) }
                    else { ProgressView().frame(width: 150, alignment: .leading) }
                    if !isCancelling { mediaNotice() }
                }
            }
        case .merging(let progress):
            HStack(spacing: 9) {
                StatusMark(state: item.state)
                VStack(alignment: .leading, spacing: 5) {
                    Text(isCancelling ? L10n.text("正在取消…") : (isMergeVerifying ? L10n.text("正在验证输出") : (progress == nil ? L10n.text("等待合并") : L10n.format("正在%@ · %d%%", mergeModeTitle, Int((progress ?? 0) * 100)))))
                        .font(AppFont.rowTitle).foregroundStyle(BrandColor.blue)
                    if isCancelling || isMergeVerifying { ProgressView().frame(width: 150, alignment: .leading) }
                    else if let progress { ProgressView(value: progress).tint(BrandColor.blue).frame(width: 150) }
                }
            }
        case .waiting:
            if item.hasVideoEdits {
                HStack(spacing: 9) {
                    StatusMark(state: item.state)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pendingTitle).font(AppFont.rowTitle).foregroundStyle(BrandColor.blue)
                        Text(pendingDetail).font(AppFont.caption).foregroundStyle(BrandColor.textSecondary)
                    }
                }
            } else {
                HStack(spacing: 9) { StatusMark(state: item.state); Text(L10n.text("等待中")).font(AppFont.rowTitle).foregroundStyle(BrandColor.textSecondary) }
            }
        case .failed(let message):
            let failure = item.failure.map { FailurePresentation(failure: $0) } ?? FailurePresentation(message: message)
            HStack(alignment: .top, spacing: 9) {
                StatusMark(state: item.state)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(failure.reason)
                        .font(AppFont.captionMedium)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(failure.reason)
                    Text(failure.solution)
                        .font(AppFont.caption)
                        .foregroundStyle(BrandColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(failure.solution)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        case .cancelled:
            HStack(spacing: 9) { StatusMark(state: item.state); Text(L10n.text("已取消")).font(AppFont.rowTitle).foregroundStyle(BrandColor.textSecondary) }
        }
    }

    @ViewBuilder private func mediaNotice(includesDetails: Bool = true) -> some View {
        if let notice = item.mediaHandling {
            if !notice.summary.isEmpty {
                Text(notice.summary)
                    .font(AppFont.caption)
                    .foregroundStyle(BrandColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(notice.warnings, id: \.self) { warning in
                Text(warning)
                    .font(AppFont.caption)
                    .foregroundStyle(BrandColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if includesDetails && !notice.information.isEmpty {
                QueueMediaDetailsButton(notice: notice, isPresented: $showMediaDetails)
            }
        }
    }

    private var rowBackground: Color {
        if case .running = item.state { return BrandColor.blue.opacity(0.075) }
        if case .merging = item.state { return BrandColor.blue.opacity(0.075) }
        return .clear
    }

    private func runningTitle(_ progress: Double?) -> String {
        if isCancelling { return L10n.text("正在取消…") }
        let phase = item.phase?.title ?? L10n.text("正在转换")
        if item.phase == .verifying { return phase }
        if let progress { return L10n.format("%@ · %d%%", phase, Int(progress * 100)) }
        return phase
    }

    private func timeText(_ seconds: Double) -> String {
        let value = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d:%02d", value / 3_600, (value / 60) % 60, value % 60)
    }

    private var pendingTitle: String {
        let operations = [
            (item.hasTrim, L10n.text("剪辑")),
            (item.crop != nil, L10n.text("裁切")),
            (item.rotation != nil, L10n.text("旋转")),
            (item.aspectRatio != nil, L10n.text("比例矫正")),
            (!item.imageAdjustment.isIdentity, L10n.text("画面调整"))
        ]
            .compactMap { $0.0 ? $0.1 : nil }
        return operations.isEmpty ? L10n.text("等待中") : L10n.format("待%@", L10n.list(operations))
    }

    private var pendingDetail: String {
        var parts: [String] = []
        if let segments = item.segmentedClip, segments.hasCuts {
            let duration = segments.keptRanges.reduce(0) { $0 + $1.duration }
            parts.append(L10n.format("保留 %d 段 · %@", segments.keptCount, trimTimeText(duration)))
        } else if let trim = item.trimRange {
            parts.append("\(timeText(trim.start)) – \(timeText(trim.end))")
        }
        if let crop = item.crop { parts.append(L10n.format("裁切为 %@", crop.summary)) }
        if let rotation = item.rotation { parts.append(rotation.title) }
        if let ratio = item.aspectRatio { parts.append(L10n.format("比例 %@", ratio.summary)) }
        if item.imageAdjustment.brightness != 0 || item.imageAdjustment.shadows != 0 {
            parts.append(L10n.format("亮度 %+d · 暗部 %d", item.imageAdjustment.brightness, item.imageAdjustment.shadows))
        }
        if item.imageAdjustment.denoise { parts.append(L10n.text("轻度降噪")) }
        return parts.joined(separator: " · ")
    }
}

/// Queue failures are intentionally concise: an actionable explanation is more
/// useful than exposing a long underlying framework error in a narrow row.
private struct FailurePresentation {
    let reason: String
    let solution: String

    init(message: String) {
        let isSmartEnhance = message.contains("智能增强") || message.contains("スマート高画質拡大") || message.localizedCaseInsensitiveContains("smart enhance")
        if isSmartEnhance {
            if message.contains("裁切") || message.contains("旋转") || message.contains("クロップ") || message.contains("回転") || message.localizedCaseInsensitiveContains("crop") || message.localizedCaseInsensitiveContains("rotation") {
                reason = L10n.text("智能增强不支持裁切或旋转")
                solution = L10n.text("请先使用普通转换，再剪辑或裁切。")
            } else if message.contains("超时") || message.contains("未响应") || message.contains("タイムアウト") || message.contains("応答しません") || message.localizedCaseInsensitiveContains("timed out") || message.localizedCaseInsensitiveContains("did not respond") {
                reason = L10n.text("智能增强处理超时")
                solution = L10n.text("请降低目标分辨率后重试。")
            } else if message.contains("macOS 27") {
                reason = L10n.text("需要 macOS 27 或更高版本")
                solution = L10n.text("请改用「智能转换」。")
            } else {
                reason = L10n.text("此视频暂不支持智能增强")
                solution = L10n.text("请使用「智能转换」先转换为新文件，然后添加新文件重试。")
            }
        } else if message.contains("未检测到视频流") || message.contains("映像ストリームが見つかりません") || message.localizedCaseInsensitiveContains("no video stream") {
            reason = L10n.text("未检测到可用视频流")
            solution = L10n.text("请确认文件可播放，或重新导出后再试。")
        } else {
            reason = L10n.text("转换未完成")
            solution = L10n.text("请重试；仍失败请使用「最稳妥转换」。")
        }
    }

    init(failure: ConversionFailure) {
        reason = failure.reason
        solution = failure.solution
    }
}

private struct SourceThumbnail: View {
    let extensionName: String
    let thumbnail: NSImage?
    var body: some View {
        ZStack {
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [BrandColor.blue.opacity(0.42), BrandColor.blue.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Mark(kind: .film, color: .white.opacity(0.92)).frame(width: 24, height: 24)
            }
        }
        .frame(width: 52, height: 38)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityLabel(L10n.format("%@ 视频", extensionName))
    }
}

private struct QueueActionButton: View {
    let mark: MarkKind
    let title: String
    var isDisabled = false
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Mark(kind: mark, color: isDisabled ? BrandColor.icon.opacity(0.35) : BrandColor.icon)
                .frame(width: 16, height: 16)
                .frame(width: 30, height: 30)
                .background(isHovering && !isDisabled ? BrandColor.selectHover : BrandColor.canvas, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(isHovering && !isDisabled ? BrandColor.selectHoverStroke : BrandColor.stroke, lineWidth: 1) }
                .shadow(color: isHovering && !isDisabled ? BrandColor.blue.opacity(0.11) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { isHovering = $0 }
        .help(L10n.text(title))
        .accessibilityLabel(L10n.text(title))
    }
}

private struct QueueRotationMenu: View {
    let current: VideoRotation?
    let isDisabled: Bool
    let select: (VideoRotation?) -> Void
    @State private var isPresented = false
    @State private var isHovering = false

    var body: some View {
        Button { isPresented.toggle() } label: {
            Mark(kind: .rotate, color: isDisabled ? BrandColor.icon.opacity(0.35) : (current == nil ? BrandColor.icon : BrandColor.blue))
                .frame(width: 16, height: 16)
                .frame(width: 30, height: 30)
                .background(current == nil && !isHovering ? BrandColor.canvas : BrandColor.selectHover, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(current == nil && !isHovering ? BrandColor.stroke : BrandColor.selectHoverStroke, lineWidth: 1) }
                .shadow(color: (current != nil || isHovering) && !isDisabled ? BrandColor.blue.opacity(0.11) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { isHovering = $0 }
        .help(L10n.text("旋转视频"))
        .accessibilityLabel(L10n.text("旋转视频"))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(spacing: 2) {
                ForEach(VideoRotation.allCases, id: \.self) { rotation in
                    rotationOption(rotation)
                }
                if current != nil {
                    Divider().padding(.vertical, 3)
                    Button(L10n.text("取消旋转")) {
                        select(nil)
                        isPresented = false
                    }
                    .buttonStyle(RotationMenuRowStyle())
                }
            }
            .padding(6)
            .frame(width: 270)
        }
    }

    private func rotationOption(_ rotation: VideoRotation) -> some View {
        Button {
            select(rotation)
            isPresented = false
        } label: {
            HStack(spacing: 8) {
                Text(rotation.title)
                Spacer(minLength: 0)
                if current == rotation { Text("✓").foregroundStyle(BrandColor.blue) }
            }
        }
        .buttonStyle(RotationMenuRowStyle())
    }
}

private struct RotationMenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.medium)
            .foregroundStyle(BrandColor.textPrimary)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(configuration.isPressed ? BrandColor.selectHover : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// Compact editor actions keep Cancel secondary and Confirm prominent without
/// inheriting the oversized spacing of the platform's default bordered styles.
struct EditorActionButtonStyle: ButtonStyle {
    let primary: Bool
    var height: CGFloat = 30
    var horizontalPadding: CGFloat? = nil
    var font: Font = AppFont.medium
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(primary ? Color.white : BrandColor.textPrimary)
            .padding(.horizontal, horizontalPadding ?? (primary ? 13 : 11))
            .frame(minHeight: height)
            .background(background(isPressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(primary ? Color.clear : BrandColor.selectStroke.opacity(0.85), lineWidth: 1)
            }
            .shadow(color: primary ? BrandColor.blue.opacity(0.18) : Color.black.opacity(0.08), radius: 1.5, y: 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.84 : 1) : 0.4)
    }

    private func background(isPressed: Bool) -> Color {
        if primary { return isPressed ? BrandColor.bluePressed : BrandColor.blue }
        return isPressed ? BrandColor.selectSurface : BrandColor.surface
    }
}

private struct EditorLoadFailure: View {
    let message: String

    var body: some View {
        VStack(spacing: 8) {
            Text(message).font(AppFont.rowTitle).foregroundStyle(.red)
            Text(L10n.text("请确认文件可播放；也可先用「智能转换」转为 MP4，再重新添加。"))
                .font(AppFont.body)
                .foregroundStyle(BrandColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }
}

private struct TrimEditor: View {
    let source: URL
    let initialRange: ClipRange?
    let initialSegments: SegmentedClip?
    let confirm: (ClipRange?, SegmentedClip?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var duration = 0.0
    @State private var frameDuration = 1.0 / 30.0
    @State private var start = 0.0
    @State private var end = 0.0
    @State private var startText = "00:00:00.000"
    @State private var endText = "00:00:00.000"
    @StateObject private var playback = TrimPlayback()
    #if NFP_LIBMPV_COMPATIBILITY
    @State private var g0Window: CompatibilityWindow?
    @ObservedObject private var compatibilityEngine = MP4FlowCompatibilityEngine.shared
    @State private var compatibilityTask: Task<Void, Never>?
    #endif
    @State private var loadError: String?
    /// Set while the code (not the user) rewrites the range, so the text fields
    /// do not bounce the new value back through their live parser.
    @State private var isApplyingProgrammaticRange = false
    @State private var inspectionTask: Task<Void, Never>?

    @State private var showsSegments = false
    @State private var segmentDraft: SegmentedClip?
    @State private var undoSegments: [SegmentedClip] = []
    private var playhead: Double { playback.sourcePosition }
    @State private var frameStepTask: Task<Void, Never>?
    @State private var frameStepUnavailable = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(source.lastPathComponent).font(AppFont.section)
                    .foregroundStyle(.primary).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                #if NFP_LIBMPV_COMPATIBILITY
                Button(PlayerText.string("Compatibility Playback", language: PlayerText.systemLanguage(preferences: [L10n.language.rawValue])), action: openG0Compatibility)
                    .accessibilityIdentifier("mp4flow-g0-compatibility")
                    .disabled(compatibilityEngine.isPreparing)
                #endif
                Picker(L10n.text("剪辑方式"), selection: $showsSegments) {
                    Text(L10n.text("单段剪辑")).tag(false)
                    Text(L10n.text("多段剪辑")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .disabled(duration <= 0)
            }

            if duration > 0 {
                if showsSegments, let draft = segmentDraft {
                    multipleSegmentControls(draft)
                } else {
                    trimCanvas
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)

                    trimTransport(boundary: rangeBoundaryActions)
                    singleRangeControls
                }
            } else if let loadError {
                EditorLoadFailure(message: loadError)
                    .frame(maxWidth: .infinity, minHeight: 260)
            } else {
                HStack(spacing: 10) { ProgressView(); Text(L10n.text("正在加载视频预览")).foregroundStyle(BrandColor.textSecondary) }
                    .frame(maxWidth: .infinity, minHeight: 260)
            }

            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if showsSegments, let draft = segmentDraft {
                    Text(L10n.format("保留 %d/%d 段 · 成片 %@", draft.keptCount, draft.segments.count, trimTimeText(draft.keptDuration)))
                        .font(AppFont.medium.monospacedDigit())
                        .foregroundStyle(draft.isValid ? BrandColor.blue : .secondary)
                }
                Spacer()
                Button(L10n.text("取消")) { dismiss() }
                    .buttonStyle(EditorActionButtonStyle(primary: false))
                Button(L10n.text(showsSegments ? "应用剪辑" : "确认剪辑")) {
                    if showsSegments { confirm(nil, segmentDraft) }
                    else { confirm(ClipRange(start: start, end: end), nil) }
                    dismiss()
                }
                .buttonStyle(EditorActionButtonStyle(primary: true))
                .disabled(duration <= 0 || (showsSegments ? segmentDraft?.isValid != true : end - start < minimumClipDuration))
            }
        }
        .padding(20)
        .frame(width: 760, height: 553, alignment: .top)
        .onAppear { loadDuration() }
        .onDisappear {
            #if NFP_LIBMPV_COMPATIBILITY
            compatibilityTask?.cancel()
            compatibilityTask=nil
            g0Window?.close();g0Window=nil
            #endif
            inspectionTask?.cancel()
            cancelSegmentFrameStep()
            playback.close()
        }
        .onExitCommand {
            if playback.preview != nil { playback.returnToEditing() }
            else { dismiss() }
        }
        .onChange(of: showsSegments) { active in
            playback.finishWheelScrub()
            if !active {
                cancelSegmentFrameStep()
                playback.returnToEditing()
            }
            if active, segmentDraft == nil {
                segmentDraft = SegmentedClip(duration: duration, keeping: ClipRange(start: start, end: end))
            }
        }
        .onChange(of: start) { value in startText = trimTimeText(value) }
        .onChange(of: end) { value in endText = trimTimeText(value) }
    }

    private var singleRangeControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.text("保留范围")).font(AppFont.section).foregroundStyle(BrandColor.textPrimary)
                Spacer()
                Text(L10n.format("原始时长 %@", trimTimeText(duration))).font(AppFont.captionMedium).foregroundStyle(BrandColor.textSecondary)
            }
            TrimRangeSlider(duration: duration, minimumLength: minimumClipDuration, start: $start, end: $end) { seek(to: $0) }
                .frame(height: 50)
            HStack(spacing: 10) {
                trimTimeField(title: "起始", text: $startText, canStepBack: canStepStartBack, canStepForward: canStepStartForward, stepBack: stepStartBack, stepForward: stepStartForward) { live in applyStart(live: live) }
                trimTimeField(title: "结束", text: $endText, canStepBack: canStepEndBack, canStepForward: canStepEndForward, stepBack: stepEndBack, stepForward: stepEndForward) { live in applyEnd(live: live) }
                keptDurationField.frame(width: 160)
            }
        }
        .padding(12)
        .background(BrandColor.selectHover, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BrandColor.selectHoverStroke.opacity(0.42), lineWidth: 1) }
    }

    private var trimCanvas: some View {
        let enablesWheel = playback.canScrubWithWheel && frameStepTask == nil
        return NativeVideoPreview(player: playback.player, onDisplayChange: playback.displayChanged)
            .overlay {
                if playback.isLoading {
                    VStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(L10n.text("正在加载视频预览")).font(AppFont.caption)
                    }
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                } else if playback.unavailable {
                    Text(L10n.text("无法加载剪辑预览"))
                        .font(AppFont.captionMedium)
                        .padding(12)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .previewCanvas()
            .playbackWheelSeek(isEnabled: enablesWheel,
                               onMove: playback.scrubByWheel,
                               onEnd: playback.finishWheelScrub)
            .help(enablesWheel ? L10n.text("在预览画面上滚动以定位，按住 Option 可微调。") : "")
    }

    private func trimTransport(timeline: SegmentedClip? = nil,
                               boundary: TrimBoundaryActions? = nil) -> some View {
        CropPlaybackControls(player: playback.player, duration: playback.duration, timeline: timeline,
                             trim: TrimTransport(position: playback.position, isPlaying: playback.isPlaying,
                                                 seek: seekTransport, toggle: playback.togglePlayback,
                                                 boundary: boundary))
    }

    private func multipleSegmentControls(_ draft: SegmentedClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                trimCanvas.frame(maxWidth: .infinity, maxHeight: .infinity)
                SegmentTrimPanel(selection: draft, playhead: playhead, playback: playback.preview,
                                 isPlaying: playback.isPlaying, seek: seek, setKept: setSegmentKept,
                                 preview: { index in
                                     cancelSegmentFrameStep()
                                     if playback.preview == .segment(index) {
                                         playback.togglePlayback()
                                     } else {
                                         playback.preview(.segment(index), ranges: [draft.range(at: index)])
                                     }
                                 })
                    .frame(width: 290)
            }
            .frame(height: 317)

            trimTransport(timeline: playback.preview == nil ? draft : nil)
                .disabled(frameStepTask != nil)

            SegmentEditControls(selection: draft, playhead: playhead, minimumLength: minimumClipDuration,
                                canUndo: !undoSegments.isEmpty, playback: playback.preview,
                                isPreparingPreview: playback.isLoading && playback.preview != nil,
                                previewUnavailable: playback.unavailable && playback.preview != nil,
                                isStepping: frameStepTask != nil, frameStepUnavailable: frameStepUnavailable,
                                split: splitSegment, undo: undoSegmentEdit, seek: seekCutTime, step: stepSegmentPlayhead,
                                togglePreview: toggleSegmentPreview)
        }
    }

    private func splitSegment(at position: Double) {
        guard var draft = segmentDraft, draft.split(at: position, minimumLength: minimumClipDuration) else { return }
        seek(to: position)
        applySegmentEdit(draft)
    }

    private func stepSegmentPlayhead(by count: Int, from position: Double?) {
        guard frameStepTask == nil else { return }
        frameStepUnavailable = false
        frameStepTask = Task { @MainActor in
            let stepped = await playback.step(by: count, from: position)
            guard !Task.isCancelled else { return }
            frameStepUnavailable = !stepped
            frameStepTask = nil
        }
    }

    private func cancelSegmentFrameStep() {
        frameStepTask?.cancel()
        frameStepTask = nil
        frameStepUnavailable = false
    }

    private func toggleSegmentPreview() {
        if playback.preview != nil {
            playback.returnToEditing()
        } else if let draft = segmentDraft, draft.isValid {
            playback.preview(.kept, ranges: draft.keptRanges)
        }
    }

    private func setSegmentKept(_ kept: Bool, index: Int) {
        guard var draft = segmentDraft else { return }
        draft.setKept(kept, at: index)
        applySegmentEdit(draft)
    }

    private func applySegmentEdit(_ draft: SegmentedClip) {
        guard let previous = segmentDraft, previous != draft else { return }
        if undoSegments.count == 64 { undoSegments.removeFirst() }
        undoSegments.append(previous)
        segmentDraft = draft
    }

    private func undoSegmentEdit() {
        if let previous = undoSegments.popLast() { segmentDraft = previous }
    }

    private func trimTimeField(title: String, text: Binding<String>, canStepBack: Bool, canStepForward: Bool, stepBack: @escaping () -> Void, stepForward: @escaping () -> Void, submit: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(L10n.text(title)).font(AppFont.captionMedium).foregroundStyle(BrandColor.textPrimary)
            EditorFrameStepButton(title: "−5", label: "后退 5 帧", isEnabled: canStepBack, action: stepBack)
            TextField("00:00:00.000", text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandColor.textPrimary)
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(BrandColor.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(BrandColor.selectStroke, lineWidth: 1) }
                .onChange(of: text.wrappedValue) { _ in
                    if !isApplyingProgrammaticRange { submit(true) }
                }
                .onSubmit { submit(false) }
            EditorFrameStepButton(title: "+5", label: "前进 5 帧", isEnabled: canStepForward, action: stepForward)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(BrandColor.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(BrandColor.selectStroke.opacity(0.8), lineWidth: 1) }
    }

    private var keptDurationField: some View {
        VStack(alignment: .center, spacing: 2) {
            Text(L10n.text("保留时长")).font(AppFont.captionMedium)
            Text(trimTimeText(end - start))
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .fixedSize()
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(BrandColor.blue)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .center)
        .background(BrandColor.selectHover.opacity(0.74), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(BrandColor.selectHoverStroke, lineWidth: 1) }
    }

    private func loadDuration() {
        inspectionTask?.cancel()
        inspectionTask = Task {
            #if NFP_LIBMPV_COMPATIBILITY
            let media: EditorMediaInfo?
            if let compatible = await MP4FlowG0Bridge.inspect(source: source) {
                media = compatible
            } else {
                media = await EditorMediaProbe.inspect(source: source)
            }
            #else
            let media = await EditorMediaProbe.inspect(source: source)
            #endif
            guard !Task.isCancelled else { return }
            guard let media else {
                loadError = L10n.text("无法加载剪辑预览")
                return
            }
            let seconds = media.duration
            duration = seconds
            frameDuration = media.frameDuration
            start = min(max(0, initialRange?.start ?? 0), max(0, seconds - minimumClipDuration))
            end = max(min(seconds, initialRange?.end ?? seconds), min(seconds, start + minimumClipDuration))
            startText = trimTimeText(start)
            endText = trimTimeText(end)
            if let initialSegments, initialSegments.isValid {
                // Keep saved choices visible if the file was replaced. The
                // export preflight checks them against the actual duration.
                segmentDraft = initialSegments
                showsSegments = true
            }
            playback.open(source: source, media: media, at: start, ffmpeg: DependencyToolResolver.resolve().ffmpeg)
        }
    }

    private func seek(to seconds: Double) {
        cancelSegmentFrameStep()
        if playback.preview != nil { playback.returnToEditing(at: seconds) }
        else { playback.seek(to: seconds) }
    }

    private func seekCutTime(to seconds: Double) {
        guard playback.preview == nil else { return }
        seekTransport(to: seconds)
    }

    private func seekTransport(to seconds: Double) {
        cancelSegmentFrameStep()
        playback.seek(to: seconds)
    }

    private var minimumClipDuration: Double { min(frameDuration, max(0.001, duration)) }
    private let frameStepCount = 5

    private var canStepStartBack: Bool { canStep(start, frameOffset: -frameStepCount, lower: 0, upper: max(0, end - minimumClipDuration)) }
    private var canStepStartForward: Bool { canStep(start, frameOffset: frameStepCount, lower: 0, upper: max(0, end - minimumClipDuration)) }
    private var canStepEndBack: Bool { canStep(end, frameOffset: -frameStepCount, lower: min(duration, start + minimumClipDuration), upper: duration) }
    private var canStepEndForward: Bool { canStep(end, frameOffset: frameStepCount, lower: min(duration, start + minimumClipDuration), upper: duration) }

    private func stepStartBack() { applyFrameStep(toStart: true, frameOffset: -frameStepCount) }
    private func stepStartForward() { applyFrameStep(toStart: true, frameOffset: frameStepCount) }
    private func stepEndBack() { applyFrameStep(toStart: false, frameOffset: -frameStepCount) }
    private func stepEndForward() { applyFrameStep(toStart: false, frameOffset: frameStepCount) }

    /// Single-range mode: the playhead is the source of truth for both edges, so
    /// the transport offers “设为段首 / 设为段尾” and the range follows the frame
    /// the user is looking at.
    private var rangeBoundaryActions: TrimBoundaryActions {
        let range = ClipRange(start: start, end: end)
        return TrimBoundaryActions(
            canSetStart: range.canMoveBoundary(.start, to: playhead, duration: duration, minimumLength: minimumClipDuration),
            canSetEnd: range.canMoveBoundary(.end, to: playhead, duration: duration, minimumLength: minimumClipDuration),
            setStart: { moveRangeBoundary(.start) },
            setEnd: { moveRangeBoundary(.end) })
    }

    #if NFP_LIBMPV_COMPATIBILITY
    private func openG0Compatibility() {
        guard compatibilityTask == nil else { return }
        let language = L10n.language
        let preference = PlayerText.systemLanguage(preferences: [language.rawValue])
        compatibilityTask = Task { @MainActor in
            defer { compatibilityTask = nil }
            guard let runtime = await compatibilityEngine.prepare(language: language), !Task.isCancelled else { return }
            if duration <= 0 { loadDuration() }
            do {
                let window = try MP4FlowG0Bridge.open(source: source, playback: playback, runtime: runtime, language: preference)
                g0Window?.close()
                g0Window = window
            } catch { CompatibilityWindow.showError(error, language: preference) }
        }
    }
    #endif

    private func moveRangeBoundary(_ edge: TrimBoundaryEdge) {
        let range = ClipRange(start: start, end: end)
        guard let moved = range.movingBoundary(edge, to: playhead, duration: duration,
                                               minimumLength: minimumClipDuration) else { return }
        isApplyingProgrammaticRange = true
        start = moved.start
        end = moved.end
        startText = trimTimeText(moved.start)
        endText = trimTimeText(moved.end)
        DispatchQueue.main.async { isApplyingProgrammaticRange = false }
    }

    private func applyFrameStep(toStart: Bool, frameOffset: Int) {
        let value = toStart ? start : end
        let lower = toStart ? 0 : min(duration, start + minimumClipDuration)
        let upper = toStart ? max(0, end - minimumClipDuration) : duration
        let stepped = steppedFrameTime(from: value, frameOffset: frameOffset, lower: lower, upper: upper)
        guard abs(stepped - value) > frameDuration / 1_000 else { return }

        isApplyingProgrammaticRange = true
        if toStart {
            start = stepped
            startText = trimTimeText(stepped)
        } else {
            end = stepped
            endText = trimTimeText(stepped)
        }
        seek(to: stepped)
        DispatchQueue.main.async { isApplyingProgrammaticRange = false }
    }

    private func canStep(_ value: Double, frameOffset: Int, lower: Double, upper: Double) -> Bool {
        abs(steppedFrameTime(from: value, frameOffset: frameOffset, lower: lower, upper: upper) - value) > frameDuration / 1_000
    }

    private func steppedFrameTime(from value: Double, frameOffset: Int, lower: Double, upper: Double) -> Double {
        guard upper >= lower else { return value }
        let epsilon = frameDuration / 10_000
        let frameIndex: Int
        if frameOffset < 0 {
            frameIndex = Int(ceil(value / frameDuration - epsilon)) + frameOffset
        } else {
            frameIndex = Int(floor(value / frameDuration + epsilon)) + frameOffset
        }
        return min(upper, max(lower, Double(frameIndex) * frameDuration))
    }

    private func applyStart(live: Bool) {
        guard let value = live ? parseLiveTime(startText) : parseTime(startText) else {
            if !live { startText = trimTimeText(start) }
            return
        }
        start = min(max(0, value), max(0, end - minimumClipDuration))
        seek(to: start)
    }
    private func applyEnd(live: Bool) {
        guard let value = live ? parseLiveTime(endText) : parseTime(endText) else {
            if !live { endText = trimTimeText(end) }
            return
        }
        end = max(min(duration, value), min(duration, start + minimumClipDuration))
        seek(to: end)
    }
    private func parseTime(_ value: String) -> Double? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = Double(trimmed), seconds >= 0 { return seconds }
        let parts = trimmed.split(separator: ":")
        guard parts.count == 3, let hours = Double(parts[0]), let minutes = Double(parts[1]), let seconds = Double(parts[2]), hours >= 0, minutes >= 0, seconds >= 0 else { return nil }
        return hours * 3_600 + minutes * 60 + seconds
    }

    /// Live updates only accept the displayed HH:MM:SS.mmm form. This avoids
    /// changing the trim point while a user is still entering a partial value.
    private func parseLiveTime(_ value: String) -> Double? {
        let pattern = #"^\d{2}:\d{2}:\d{2}\.\d{3}$"#
        guard value.range(of: pattern, options: .regularExpression) != nil else { return nil }
        return parseTime(value)
    }
}

private enum CropAspect: String, CaseIterable, Identifiable {
    case original = "原始", landscape = "16:9", portrait = "9:16", standard = "4:3", verticalStandard = "3:4", square = "1:1"
    var id: String { rawValue }
    var ratio: Double? {
        switch self {
        case .original: nil
        case .landscape: 16.0 / 9.0
        case .portrait: 9.0 / 16.0
        case .standard: 4.0 / 3.0
        case .verticalStandard: 3.0 / 4.0
        case .square: 1
        }
    }
}

private struct FrameEditor: View {
    let source: URL
    let initialCrop: CropRect?
    let initialAspectRatio: DisplayAspectRatio?
    let initialImageAdjustment: ImageAdjustment
    let rotation: VideoRotation?
    let confirm: (CropRect?, DisplayAspectRatio?, ImageAdjustment) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var mediaDuration = 0.0
    @State private var sourceWidth = 0
    @State private var sourceHeight = 0
    @State private var crop: CropRect?
    private enum Mode { case crop, ratio, adjustment }
    @State private var mode = Mode.crop
    @State private var imageAdjustment = ImageAdjustment()
    @State private var showsOriginal = false
    @State private var colorPreviewReady = false
    @State private var previewWorkingSpace = SDRWorkingSpace.rec709
    @State private var colorPreviewUnavailable = false
    @State private var sourceIsHDR = false
    @State private var aspectRatio: DisplayAspectRatio?
    @State private var ratioPreset: AspectRatioPreset = .original
    @State private var ratioWidthText = "16"
    @State private var ratioHeightText = "9"
    @State private var sourcePixelRatio = 1.0
    @State private var xText = "0"
    @State private var yText = "0"
    @State private var widthText = "0"
    @State private var heightText = "0"
    @FocusState private var focusedCropField: String?
    @State private var loadError: String?
    @State private var inspectionTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(L10n.text("画面编辑")).font(AppFont.section).foregroundStyle(BrandColor.textPrimary)
                Text(source.lastPathComponent).font(AppFont.caption).foregroundStyle(BrandColor.textSecondary).lineLimit(1)
            }
            HStack(spacing: 8) {
                editorTab("裁切画面", detail: "去掉画面边缘，保留选中区域。", icon: .crop, active: mode == .crop) { mode = .crop }
                editorTab("比例矫正", detail: "修正画面拉伸，不新增裁切。", icon: .aspectRatio, active: mode == .ratio) { mode = .ratio }
                editorTab("画面调整", detail: "提亮暗部，改善偏暗画面。", icon: .sun, active: mode == .adjustment) { mode = .adjustment }
            }
            .disabled(!mediaReady)
            // Keep the full editor scaffold present during asynchronous inspection.
            // Replacing a short loading sheet with taller content can leave macOS
            // using the original vertical origin and clip the header on first open.
            ZStack {
                if mediaReady {
                    if mode != .crop {
                        AspectCorrectionPreview(player: player, sourceWidth: sourceWidth, sourceHeight: sourceHeight,
                            crop: crop ?? fullRect, pixelRatio: sourcePixelRatio, rotation: rotation, correction: aspectRatio)
                    } else {
                        GeometryReader { proxy in
                            let fitted = AspectPreviewLayout.fitted(ratio: sourceDisplayRatio, in: proxy.size)
                            NativeVideoPreview(player: player)
                                .frame(width: fitted.width, height: fitted.height)
                                .position(x: fitted.midX, y: fitted.midY)
                        }
                        if let crop {
                            CropGuide(crop: crop, sourceWidth: sourceWidth, sourceHeight: sourceHeight, displayAspectRatio: sourceDisplayRatio) { applyGuideCrop($0) }
                        }
                    }
                } else if let loadError {
                    EditorLoadFailure(message: loadError)
                } else {
                    HStack(spacing: 10) { ProgressView(); Text(L10n.text("正在加载视频预览")) }
                        .foregroundStyle(BrandColor.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 230)
            .previewCanvas()
            .overlay(alignment: .bottom) {
                if let adjustmentNotice {
                    Text(L10n.text(adjustmentNotice))
                        .font(AppFont.caption)
                        .foregroundStyle(sourceIsHDR || colorPreviewUnavailable ? BrandColor.warning : BrandColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(BrandColor.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 7))
                        .padding(10)
                }
            }

            CropPlaybackControls(player: player, duration: mediaDuration)
                .disabled(!mediaReady)
            Group {
                switch mode {
                case .crop: cropParameters
                case .ratio: ratioParameters
                case .adjustment: adjustmentParameters
                }
            }
            .disabled(!mediaReady)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .padding(12)
            .background(BrandColor.selectSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BrandColor.selectStroke, lineWidth: 1) }
            HStack(spacing: 8) {
                if invalidRatio {
                    Button(L10n.text("请输入有效比例（1:10–10:1）。")) { mode = .ratio }
                        .buttonStyle(.plain).foregroundStyle(BrandColor.warning)
                        .accessibilityIdentifier("geometry.invalid")
                } else {
                    Group {
                        Text(L10n.format("视频尺寸：%d × %d", sourceWidth, sourceHeight))
                        Text(L10n.format("时长：%@", minuteSecondText(mediaDuration)))
                    }
                    .opacity(mediaReady ? 1 : 0)
                    .accessibilityHidden(!mediaReady)
                }
                Spacer(minLength: 8)
                Button(L10n.text("取消")) { dismiss() }
                    .buttonStyle(EditorActionButtonStyle(primary: false)).keyboardShortcut(.cancelAction)
                Button(L10n.text("应用编辑")) {
                    confirm(crop.flatMap { isFull($0) ? nil : $0 }, aspectRatio, imageAdjustment)
                    dismiss()
                }
                .buttonStyle(EditorActionButtonStyle(primary: true))
                .disabled(!mediaReady || crop == nil || invalidRatio || (!imageAdjustment.isIdentity && (!colorPreviewReady || sourceIsHDR)))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("geometry.apply")
            }
            .font(AppFont.caption).foregroundStyle(BrandColor.textSecondary)
        }
        .padding(20)
        .frame(width: 820, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { loadMedia() }
        .onChange(of: imageAdjustment) { value in
            if value.isIdentity { showsOriginal = false }
            updateImagePreview()
        }
        .onChange(of: showsOriginal) { _ in updateImagePreview() }
        .onChange(of: mode) { _ in showsOriginal = false }
        .onChange(of: focusedCropField) { _ in syncFields() }
        .onDisappear {
            inspectionTask?.cancel()
            player?.pause()
            player?.currentItem?.asset.cancelLoading()
            player?.replaceCurrentItem(with: nil)
        }
    }

    private var mediaReady: Bool { sourceWidth > 0 && sourceHeight > 0 }

    // Status messages live over the fixed preview canvas, so slow color loading
    // and unsupported HDR do not resize a sheet opened on saved adjustments.
    private var adjustmentNotice: String? {
        guard mediaReady, mode == .adjustment else { return nil }
        if sourceIsHDR { return "HDR 视频暂不支持画面调整" }
        if colorPreviewUnavailable { return "请先转换为 MP4，再调整亮度。" }
        return colorPreviewReady ? nil : "正在加载画面预览…"
    }

    private var sourceDisplayRatio: Double {
        AspectGeometry.displayRatio(width: sourceWidth, height: sourceHeight, pixelRatio: sourcePixelRatio, rotation: nil)
    }
    private var invalidRatio: Bool {
        ratioPreset == .custom && DisplayAspectRatio(widthText: ratioWidthText, heightText: ratioHeightText) == nil
    }
    private func editorTab(_ title: String, detail: String, icon: TablerIconName, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TablerIcon(name: icon, color: BrandColor.blue).frame(width: 21, height: 21)
                    Text(L10n.text(title))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(active ? BrandColor.blue : BrandColor.textPrimary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    TablerIcon(name: .circleCheck, color: BrandColor.blue)
                        .frame(width: 16, height: 16).opacity(active ? 1 : 0)
                }
                Text(L10n.text(detail)).font(AppFont.caption)
                    .foregroundStyle(BrandColor.textSecondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88, alignment: .leading)
            .background(active ? BrandColor.blue.opacity(0.06) : BrandColor.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(active ? BrandColor.blue : BrandColor.selectStroke, lineWidth: active ? 1.5 : 1) }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.text(title))
        .accessibilityHint(L10n.text(detail))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(icon == .crop ? "geometry.crop" : (icon == .sun ? "geometry.adjustment" : "geometry.ratio"))
    }
    private var adjustmentParameters: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                adjustmentSlider("亮度", value: Binding(
                    get: { Double(imageAdjustment.brightness) },
                    set: { imageAdjustment = ImageAdjustment(brightness: Int($0.rounded()), shadows: imageAdjustment.shadows, denoise: imageAdjustment.denoise) }
                ), range: -100...100, identifier: "image.brightness")
                adjustmentSlider("暗部提亮", value: Binding(
                    get: { Double(imageAdjustment.shadows) },
                    set: { imageAdjustment = ImageAdjustment(brightness: imageAdjustment.brightness, shadows: Int($0.rounded()), denoise: imageAdjustment.denoise) }
                ), range: 0...100, identifier: "image.shadows")
                Toggle(L10n.text("降噪"), isOn: Binding(
                    get: { imageAdjustment.denoise },
                    set: { imageAdjustment = ImageAdjustment(brightness: imageAdjustment.brightness, shadows: imageAdjustment.shadows, denoise: $0) }
                ))
                .toggleStyle(.checkbox).fixedSize()
                .disabled(!colorPreviewReady || sourceIsHDR)
                .accessibilityIdentifier("image.denoise")
                .help(L10n.text("轻度抑制噪点，可能略微柔化细节。"))
                Rectangle().fill(BrandColor.selectStroke).frame(width: 1, height: 20)
                Button { showsOriginal.toggle() } label: {
                    HStack(spacing: 6) {
                        TablerIcon(name: .video, color: showsOriginal ? .white : BrandColor.blue).frame(width: 14, height: 14)
                        Text(L10n.text("对比原片")).lineLimit(1)
                    }
                    .fixedSize()
                }
                    .buttonStyle(EditorToolButtonStyle(isActive: showsOriginal))
                    .disabled(imageAdjustment.isIdentity || !colorPreviewReady)
                    .accessibilityAddTraits(showsOriginal ? .isSelected : [])
                    .accessibilityIdentifier("image.compare")
                    .help(L10n.text("对比原始亮度，保留当前裁切与比例。"))
                Button { imageAdjustment = ImageAdjustment(); showsOriginal = false } label: {
                    editorToolLabel("还原调整", icon: .refresh)
                }
                    .buttonStyle(EditorToolButtonStyle(isActive: false))
                    .disabled(imageAdjustment.isIdentity)
                    .accessibilityIdentifier("image.reset")
            }
        }
        .font(AppFont.caption).fixedSize(horizontal: false, vertical: true)
    }

    private func editorToolLabel(_ title: String, icon: TablerIconName) -> some View {
        HStack(spacing: 6) {
            TablerIcon(name: icon, color: BrandColor.blue).frame(width: 14, height: 14)
            Text(L10n.text(title)).lineLimit(1)
        }
        .fixedSize()
    }

    private func adjustmentSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, identifier: String) -> some View {
        HStack(spacing: 8) {
            Text(L10n.text(title)).font(AppFont.captionMedium).foregroundStyle(BrandColor.textPrimary)
                .lineLimit(1).fixedSize()
            Slider(value: value, in: range).tint(BrandColor.blue)
                .frame(minWidth: 64)
                .disabled(!colorPreviewReady || sourceIsHDR)
                .accessibilityLabel(L10n.text(title)).accessibilityIdentifier(identifier)
            Text(String(format: "%+d", Int(value.wrappedValue)))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(BrandColor.textSecondary).frame(width: 30, alignment: .trailing)
        }
        .frame(maxWidth: .infinity)
    }

    private func updateImagePreview() {
        guard colorPreviewReady, let item = player?.currentItem else { return }
        // Assign a fresh composition so a paused AVPlayer re-renders its current
        // frame too (Apple QA1966); no seeks, proxy encodes or frame caches.
        item.videoComposition = (showsOriginal ? ImageAdjustment() : imageAdjustment).composition(for: item.asset, workingSpace: previewWorkingSpace)
    }

    private var cropParameters: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.text("宽高比")).font(AppFont.captionMedium).foregroundStyle(BrandColor.textSecondary)
                    .lineLimit(1).fixedSize()
                ForEach(CropAspect.allCases) { aspect in
                    Button(L10n.text(aspect.rawValue)) { applyAspect(aspect) }
                        .buttonStyle(CropAspectButtonStyle(isActive: isAspectActive(aspect)))
                }
            }
            .fixedSize()
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                cropField("X", text: $xText); cropField("Y", text: $yText)
                cropField("W", text: $widthText); cropField("H", text: $heightText)
            }
        }
    }
    private var ratioParameters: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(AspectRatioPreset.allCases) { preset in
                    Button(preset.title) { selectRatio(preset) }
                        .buttonStyle(CropAspectButtonStyle(isActive: ratioPreset == preset))
                        .accessibilityIdentifier("geometry.preset." + preset.rawValue)
                }
                if ratioPreset == .custom {
                    ratioField("比例宽", shortTitle: "宽", text: $ratioWidthText, identifier: "geometry.width")
                    Text(":").font(AppFont.captionMedium).foregroundStyle(BrandColor.textSecondary)
                    ratioField("比例高", shortTitle: "高", text: $ratioHeightText, identifier: "geometry.height")
                }
                Spacer(minLength: 0)
            }
        }
    }
    private func ratioField(_ title: String, shortTitle: String, text: Binding<String>, identifier: String) -> some View {
        HStack(spacing: 6) {
            Text(L10n.text(shortTitle)).font(AppFont.caption).foregroundStyle(BrandColor.textSecondary)
                .lineLimit(1).fixedSize()
            TextField("", text: text)
                .textFieldStyle(.plain).font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandColor.textPrimary).frame(width: 44)
                .accessibilityLabel(L10n.text(title)).accessibilityIdentifier(identifier)
                .onChange(of: text.wrappedValue) { _ in
                    if ratioPreset == .custom, let ratio = DisplayAspectRatio(widthText: ratioWidthText, heightText: ratioHeightText) { aspectRatio = ratio }
                }
        }
        .padding(.horizontal, 8).frame(height: 28)
        .background(BrandColor.surface, in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).stroke(invalidRatio ? BrandColor.warning : BrandColor.selectStroke, lineWidth: 1) }
    }
    private func selectRatio(_ preset: AspectRatioPreset) {
        if preset == .custom && aspectRatio == nil { seedOriginalRatio() }
        ratioPreset = preset
        if preset == .original { aspectRatio = nil; seedOriginalRatio() }
        else if let ratio = preset.ratio {
            aspectRatio = ratio
            ratioWidthText = String(ratio.width); ratioHeightText = String(ratio.height)
        } else { aspectRatio = DisplayAspectRatio(widthText: ratioWidthText, heightText: ratioHeightText) }
    }

    private func seedOriginalRatio() {
        let frame = crop ?? fullRect
        let displayRatio = AspectGeometry.displayRatio(width: frame.width, height: frame.height, pixelRatio: sourcePixelRatio, rotation: rotation)
        let exact = abs(sourcePixelRatio - 1) < 0.000001
            ? DisplayAspectRatio(width: rotation?.swapsDimensions == true ? frame.height : frame.width,
                                 height: rotation?.swapsDimensions == true ? frame.width : frame.height) : nil
        if let ratio = exact ?? DisplayAspectRatio.approximating(displayRatio) {
            ratioWidthText = String(ratio.width)
            ratioHeightText = String(ratio.height)
        }
    }

    private func cropField(_ title: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Text(L10n.text(title)).font(AppFont.caption).foregroundStyle(BrandColor.textSecondary)
                .lineLimit(1).fixedSize()
            TextField("0", text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandColor.textPrimary)
                .frame(width: 44)
                .accessibilityLabel(L10n.text(title))
                .accessibilityIdentifier("crop.field." + title.lowercased())
                .focused($focusedCropField, equals: title)
                .onChange(of: text.wrappedValue) { _ in applyFields() }
                .onSubmit { applyFields(); syncFields() }
        }
        .padding(.horizontal, 8).frame(height: 28)
        .background(BrandColor.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(BrandColor.selectStroke, lineWidth: 1) }
    }

    private func loadMedia() {
        inspectionTask?.cancel()
        inspectionTask = Task {
            let previewPlayer = AVPlayer(url: source)
            previewPlayer.actionAtItemEnd = .pause
            player = previewPlayer
            let media = await EditorMediaProbe.inspect(source: source)
            guard !Task.isCancelled else { return }
            guard let media else {
                loadError = L10n.text("无法加载画面预览")
                return
            }
            sourceWidth = media.width
            sourceHeight = media.height
            sourcePixelRatio = media.pixelRatio
            aspectRatio = initialAspectRatio
            imageAdjustment = initialImageAdjustment
            mode = !initialImageAdjustment.isIdentity ? .adjustment : (initialAspectRatio != nil ? .ratio : .crop)
            sourceIsHDR = media.isHDR
            previewWorkingSpace = SDRWorkingSpace(colorTransfer: media.colorTransfer)
            ratioPreset = initialAspectRatio.flatMap { ratio in AspectRatioPreset.allCases.first { $0.ratio == ratio } } ?? (initialAspectRatio == nil ? .original : .custom)
            if let initialAspectRatio {
                ratioWidthText = String(initialAspectRatio.width); ratioHeightText = String(initialAspectRatio.height)
            }
            mediaDuration = media.duration
            crop = initialCrop.map(normalized) ?? fullRect
            if initialAspectRatio == nil { seedOriginalRatio() }
            syncFields()
            // Seek once after the player has a valid item so the first
            // decodable frame is presented without requiring playback.
            let previewTime = CMTime(seconds: min(max(media.duration * 0.01, 0.04), 0.2), preferredTimescale: 600)
            previewPlayer.seek(to: previewTime, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                previewPlayer.pause()
            }
            guard !sourceIsHDR, let asset = previewPlayer.currentItem?.asset else { return }
            do {
                let playable = try await asset.load(.isPlayable)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                _ = try await asset.load(.duration)
                if let track = tracks.first { _ = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate) }
                guard !Task.isCancelled else { return }
                colorPreviewReady = playable && !tracks.isEmpty
                colorPreviewUnavailable = !colorPreviewReady
                updateImagePreview()
            } catch {
                guard !Task.isCancelled else { return }
                colorPreviewUnavailable = true
            }
        }
    }

    private func applyAspect(_ aspect: CropAspect) {
        guard let ratio = aspect.ratio else { crop = fullRect; syncFields(); return }
        crop = CropGeometry.centered(ratio: ratio / sourcePixelRatio, sourceWidth: sourceWidth, sourceHeight: sourceHeight)
        syncFields()
    }

    private func applyFields() {
        guard let x = Int(xText), let y = Int(yText), let width = Int(widthText), let height = Int(heightText), sourceWidth > 0, sourceHeight > 0 else { return }
        let entered = CropRect(x: x, y: y, width: width, height: height)
        crop = isFull(entered) ? fullRect : CropGeometry.normalized(entered, sourceWidth: sourceWidth, sourceHeight: sourceHeight)
    }

    private func applyGuideCrop(_ updated: CropRect) {
        crop = normalized(updated)
        syncFields()
    }

    private var fullRect: CropRect { CropRect(x: 0, y: 0, width: sourceWidth, height: sourceHeight) }
    private func isFull(_ rect: CropRect) -> Bool { rect == fullRect }
    private func normalized(_ rect: CropRect) -> CropRect {
        CropGeometry.normalized(rect, sourceWidth: sourceWidth, sourceHeight: sourceHeight) ?? fullRect
    }
    private func syncFields() {
        guard let crop else { return }
        xText = "\(crop.x)"; yText = "\(crop.y)"; widthText = "\(crop.width)"; heightText = "\(crop.height)"
    }
    private func isAspectActive(_ aspect: CropAspect) -> Bool {
        guard let crop else { return aspect == .original }
        guard let ratio = aspect.ratio else { return isFull(crop) }
        return !isFull(crop) && abs(Double(crop.width) / Double(crop.height) * sourcePixelRatio - ratio) < 0.01
    }
}

private struct CropGuide: View {
    let crop: CropRect
    let sourceWidth: Int
    let sourceHeight: Int
    var displayAspectRatio: Double? = nil
    let onChange: (CropRect) -> Void
    @State private var moveOrigin: CropRect?
    @State private var resizeOrigin: CropRect?

    /// Eight handles make the frame feel like a native editing canvas while
    /// retaining the four-corner resize behaviour people expect.
    private enum Handle: CaseIterable {
        case topLeading, top, topTrailing, trailing, bottomTrailing, bottom, bottomLeading, leading
    }

    var body: some View {
        GeometryReader { proxy in
            let videoRect = fittedVideoRect(in: proxy.size)
            let frame = guideFrame(in: videoRect)
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .stroke(BrandColor.blue, lineWidth: 2)
                    .background(Color.clear.contentShape(Rectangle()))
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .shadow(color: .black.opacity(0.35), radius: 2)
                    .gesture(moveGesture(in: videoRect))

                ForEach(Handle.allCases, id: \.self) { handle in
                    resizeHandle(handle, in: frame)
                        .gesture(resizeGesture(handle, in: videoRect))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("裁切区域，可拖动移动或调整四角"))
    }

    private func fittedVideoRect(in size: CGSize) -> CGRect {
        let videoRatio = CGFloat(displayAspectRatio ?? Double(sourceWidth) / Double(sourceHeight))
        let containerRatio = size.width / size.height
        if containerRatio > videoRatio {
            let height = size.height
            let width = height * videoRatio
            return CGRect(x: (size.width - width) / 2, y: 0, width: width, height: height)
        }
        let width = size.width
        let height = width / videoRatio
        return CGRect(x: 0, y: (size.height - height) / 2, width: width, height: height)
    }

    private func guideFrame(in videoRect: CGRect) -> CGRect {
        CGRect(
            x: videoRect.minX + CGFloat(crop.x) / CGFloat(sourceWidth) * videoRect.width,
            y: videoRect.minY + CGFloat(crop.y) / CGFloat(sourceHeight) * videoRect.height,
            width: CGFloat(crop.width) / CGFloat(sourceWidth) * videoRect.width,
            height: CGFloat(crop.height) / CGFloat(sourceHeight) * videoRect.height
        )
    }

    private func resizeHandle(_ handle: Handle, in frame: CGRect) -> some View {
        let point: CGPoint = switch handle {
        case .topLeading: CGPoint(x: frame.minX, y: frame.minY)
        case .top: CGPoint(x: frame.midX, y: frame.minY)
        case .topTrailing: CGPoint(x: frame.maxX, y: frame.minY)
        case .trailing: CGPoint(x: frame.maxX, y: frame.midY)
        case .bottomLeading: CGPoint(x: frame.minX, y: frame.maxY)
        case .bottomTrailing: CGPoint(x: frame.maxX, y: frame.maxY)
        case .bottom: CGPoint(x: frame.midX, y: frame.maxY)
        case .leading: CGPoint(x: frame.minX, y: frame.midY)
        }
        return Circle()
            .fill(BrandColor.surface)
            .frame(width: 12, height: 12)
            .overlay { Circle().stroke(BrandColor.blue, lineWidth: 2) }
            .position(point)
            .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
            .accessibilityLabel(L10n.text("调整裁切区域"))
    }

    private func moveGesture(in videoRect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if moveOrigin == nil { moveOrigin = crop }
                guard let origin = moveOrigin else { return }
                let dx = Int((value.translation.width / videoRect.width * CGFloat(sourceWidth)).rounded())
                let dy = Int((value.translation.height / videoRect.height * CGFloat(sourceHeight)).rounded())
                onChange(constrained(CropRect(x: origin.x + dx, y: origin.y + dy, width: origin.width, height: origin.height)))
            }
            .onEnded { _ in moveOrigin = nil }
    }

    private func resizeGesture(_ handle: Handle, in videoRect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if resizeOrigin == nil { resizeOrigin = crop }
                guard let origin = resizeOrigin else { return }
                let dx = Int((value.translation.width / videoRect.width * CGFloat(sourceWidth)).rounded())
                let dy = Int((value.translation.height / videoRect.height * CGFloat(sourceHeight)).rounded())
                onChange(resized(origin, handle: handle, dx: dx, dy: dy))
            }
            .onEnded { _ in resizeOrigin = nil }
    }

    private func resized(_ origin: CropRect, handle: Handle, dx: Int, dy: Int) -> CropRect {
        let right = origin.x + origin.width
        let bottom = origin.y + origin.height
        let minSide = 32
        switch handle {
        case .topLeading:
            let x = min(max(0, origin.x + dx), right - minSide)
            let y = min(max(0, origin.y + dy), bottom - minSide)
            return constrained(CropRect(x: x, y: y, width: right - x, height: bottom - y))
        case .top:
            let y = min(max(0, origin.y + dy), bottom - minSide)
            return constrained(CropRect(x: origin.x, y: y, width: origin.width, height: bottom - y))
        case .topTrailing:
            let y = min(max(0, origin.y + dy), bottom - minSide)
            let rightEdge = max(origin.x + minSide, min(sourceWidth, right + dx))
            return constrained(CropRect(x: origin.x, y: y, width: rightEdge - origin.x, height: bottom - y))
        case .trailing:
            let rightEdge = max(origin.x + minSide, min(sourceWidth, right + dx))
            return constrained(CropRect(x: origin.x, y: origin.y, width: rightEdge - origin.x, height: origin.height))
        case .bottomLeading:
            let x = min(max(0, origin.x + dx), right - minSide)
            let bottomEdge = max(origin.y + minSide, min(sourceHeight, bottom + dy))
            return constrained(CropRect(x: x, y: origin.y, width: right - x, height: bottomEdge - origin.y))
        case .bottomTrailing:
            let rightEdge = max(origin.x + minSide, min(sourceWidth, right + dx))
            let bottomEdge = max(origin.y + minSide, min(sourceHeight, bottom + dy))
            return constrained(CropRect(x: origin.x, y: origin.y, width: rightEdge - origin.x, height: bottomEdge - origin.y))
        case .bottom:
            let bottomEdge = max(origin.y + minSide, min(sourceHeight, bottom + dy))
            return constrained(CropRect(x: origin.x, y: origin.y, width: origin.width, height: bottomEdge - origin.y))
        case .leading:
            let x = min(max(0, origin.x + dx), right - minSide)
            return constrained(CropRect(x: x, y: origin.y, width: right - x, height: origin.height))
        }
    }

    private func constrained(_ value: CropRect) -> CropRect {
        let minimum = 32
        let x = max(0, min(sourceWidth - minimum, even(value.x)))
        let y = max(0, min(sourceHeight - minimum, even(value.y)))
        let width = max(minimum, min(sourceWidth - x, even(value.width)))
        let height = max(minimum, min(sourceHeight - y, even(value.height)))
        return CropRect(x: x, y: y, width: width, height: height)
    }

    private func even(_ value: Int) -> Int { value / 2 * 2 }
}

private struct EditorToolButtonStyle: ButtonStyle {
    let isActive: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.captionMedium)
            .foregroundStyle(isActive ? Color.white : BrandColor.blue)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isActive ? BrandColor.blue : (configuration.isPressed ? BrandColor.selectHover : BrandColor.surface),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isActive ? BrandColor.blue : BrandColor.selectHoverStroke.opacity(0.65), lineWidth: 1)
            }
            .shadow(color: BrandColor.blue.opacity(isEnabled ? 0.06 : 0), radius: 2, y: 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

private struct CropAspectButtonStyle: ButtonStyle {
    let isActive: Bool
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.captionMedium)
            .foregroundStyle(isActive ? .white : BrandColor.textSecondary)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(isActive ? BrandColor.blue : BrandColor.selectSurface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(isActive ? BrandColor.blue : BrandColor.selectStroke, lineWidth: 1) }
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Cropping keeps transport controls outside the video canvas. This gives the
/// crop rectangle the whole preview to work in without blocking play, seeking,
/// volume, or skip actions.
private struct TrimTransport {
    let position: Double
    let isPlaying: Bool
    let seek: (Double) -> Void
    let toggle: () -> Void
    /// Present only in single-range editing, where the playhead can be pushed
    /// onto either edge of the kept range.
    var boundary: TrimBoundaryActions? = nil
}

struct TrimBoundaryActions {
    let canSetStart: Bool
    let canSetEnd: Bool
    let setStart: () -> Void
    let setEnd: () -> Void
}

private struct CropPlaybackControls: View {
    let player: AVPlayer?
    let duration: Double
    var timeline: SegmentedClip? = nil
    var trim: TrimTransport? = nil
    @StateObject private var playback = EditorPlaybackObservation()
    @State private var volume = Float(1)
    @State private var boundaryActionsWidth: CGFloat = 0

    private var currentTime: Double {
        get { trim?.position ?? playback.currentTime }
        nonmutating set { playback.currentTime = newValue }
    }
    private var isPlaying: Bool {
        get { trim?.isPlaying ?? playback.isPlaying }
        nonmutating set { playback.isPlaying = newValue }
    }

    var body: some View {
        HStack(spacing: 12) {
            transportButton(icon: .playerSkipBack, title: "后退 5 秒") { move(by: -5) }
            transportButton(icon: isPlaying ? .playerPause : .playerPlay, title: isPlaying ? "暂停" : "播放") { togglePlayback() }
            transportButton(icon: .playerSkipForward, title: "前进 5 秒") { move(by: 5) }

            Text(minuteSecondText(currentTime))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandColor.textSecondary)
                .frame(width: duration >= 3_600 ? 60 : 48, alignment: .trailing)
            if trim != nil {
                TrimPlayheadSlider(selection: timeline, value: currentTime, duration: duration, seek: seek)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .overlay(alignment: .topLeading) {
                        if let boundary = trim?.boundary {
                            GeometryReader { geometry in
                                let fraction = duration > 0 ? min(max(currentTime / duration, 0), 1) : 0
                                let halfWidth = boundaryActionsWidth / 2
                                let center = min(max(geometry.size.width * fraction, halfWidth), max(halfWidth, geometry.size.width - halfWidth))
                                HStack(spacing: 6) {
                                    boundaryButton(.start, isEnabled: boundary.canSetStart, action: boundary.setStart)
                                    boundaryButton(.end, isEnabled: boundary.canSetEnd, action: boundary.setEnd)
                                }
                                .fixedSize()
                                .background(GeometryReader { proxy in
                                    Color.clear.preference(key: BoundaryActionsWidthKey.self, value: proxy.size.width)
                                })
                                .position(x: center, y: geometry.size.height + 17)
                            }
                        }
                    }
                    .onPreferenceChange(BoundaryActionsWidthKey.self) { boundaryActionsWidth = $0 }
            } else {
                Slider(value: Binding(get: { currentTime }, set: { seek(to: $0) }), in: 0...max(0.1, duration))
                    .tint(BrandColor.blue)
                    .accessibilityLabel(L10n.text("播放进度"))
                    .help(L10n.text("播放进度"))
            }
            Text(minuteSecondText(duration))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(BrandColor.textSecondary)
                .frame(width: duration >= 3_600 ? 60 : 48, alignment: .leading)

            TablerIcon(name: .volume, color: BrandColor.icon)
                .frame(width: 15, height: 15)
            Slider(value: Binding(get: { Double(volume) }, set: { value in
                volume = Float(value)
                player?.volume = volume
            }), in: 0...1)
                .tint(BrandColor.blue)
                .frame(width: 68)
                .accessibilityLabel(L10n.text("音量"))
                .help(L10n.text("音量"))
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(BrandColor.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BrandColor.selectStroke, lineWidth: 1).allowsHitTesting(false) }
        .zIndex(trim?.boundary == nil ? 0 : 1)
        .onAppear { attachPlayback(to: player) }
        .onChange(of: player) { newPlayer in
            attachPlayback(to: newPlayer)
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { notification in
            guard let endedItem = notification.object as? AVPlayerItem,
                  endedItem === player?.currentItem else { return }
            // The last periodic tick can arrive before AVPlayer changes status
            // to paused; update the button even when no further ticks follow.
            isPlaying = false
        }
        .onDisappear { playback.detach() }
    }

    private func transportButton(icon: TablerIconName, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TablerIcon(name: icon, color: BrandColor.textPrimary)
                .frame(width: 16, height: 16)
                .frame(width: 20, height: 24)
        }
        .buttonStyle(.plain)
        .help(L10n.text(title))
        .accessibilityLabel(L10n.text(title))
    }

    private func boundaryButton(_ edge: TrimBoundaryEdge, isEnabled: Bool,
                               action: @escaping () -> Void) -> some View {
        Button(edge.title, action: action)
            .buttonStyle(TrimBoundaryButtonStyle())
            .fixedSize()
            .disabled(!isEnabled)
            .help(edge.actionLabel)
            .accessibilityLabel(edge.actionLabel)
            .accessibilityIdentifier("trim.boundary.\(edge == .start ? "start" : "end")")
    }

    private func attachPlayback(to player: AVPlayer?) {
        if trim == nil { playback.attach(to: player) }
        if let player { volume = player.volume }
    }

    private func togglePlayback() {
        if let trim { trim.toggle(); return }
        guard let player else { return }
        if player.timeControlStatus == .playing {
            player.pause()
            isPlaying = false
        } else {
            if currentTime >= max(0.1, duration - 0.05) { seek(to: 0) }
            player.play()
            isPlaying = true
        }
    }

    private func move(by seconds: Double) { seek(to: currentTime + seconds) }

    private func seek(to seconds: Double) {
        let value = min(max(0, seconds), duration)
        if let trim { trim.seek(value); return }
        currentTime = value
        player?.seek(to: CMTime(seconds: value, preferredTimescale: 60_000), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

private struct BoundaryActionsWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct TrimBoundaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.captionMedium)
            .foregroundStyle(BrandColor.blue)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(configuration.isPressed ? BrandColor.selectHover : BrandColor.surface,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(BrandColor.blue.opacity(0.22), lineWidth: 1)
            }
            .shadow(color: BrandColor.blue.opacity(isEnabled ? 0.12 : 0), radius: 3, y: 2)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

private struct TrimRangeSlider: View {
    let duration: Double
    let minimumLength: Double
    @Binding var start: Double
    @Binding var end: Double
    let onSeek: (Double) -> Void
    @State private var startDragOrigin: Double?
    @State private var endDragOrigin: Double?

    var body: some View {
        GeometryReader { geometry in
            let horizontalInset: CGFloat = 4
            let width = max(1, geometry.size.width - horizontalInset * 2)
            let lower = CGFloat(start / duration) * width + horizontalInset
            let upper = CGFloat(end / duration) * width + horizontalInset
            ZStack(alignment: .leading) {
                VStack(spacing: 4) {
                    ZStack(alignment: .leading) {
                        Capsule().fill(BrandColor.selectStroke.opacity(0.55)).frame(height: 7)
                        Capsule().fill(BrandColor.blue).frame(width: max(0, upper - lower), height: 7).offset(x: lower)
                    }
                    HStack(spacing: 0) {
                        ForEach(0...6, id: \.self) { index in
                            VStack(spacing: 2) {
                                Rectangle().fill(BrandColor.selectStroke).frame(width: 1, height: 5)
                                Text(minuteSecondText(Double(index) / 6 * duration))
                                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                                    .foregroundStyle(BrandColor.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: index == 0 ? .leading : (index == 6 ? .trailing : .center))
                        }
                    }
                }
                handle(at: lower).gesture(drag(in: geometry.size, edge: .start))
                handle(at: upper).gesture(drag(in: geometry.size, edge: .end))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("剪辑范围"))
    }

    private func handle(at position: CGFloat) -> some View {
        Circle().fill(BrandColor.surface).frame(width: 18, height: 18)
            .overlay { Circle().stroke(BrandColor.blue, lineWidth: 1.5) }
            .shadow(color: Color.black.opacity(0.12), radius: 2, y: 1)
            .frame(width: 26, height: 26)
            .contentShape(Circle())
            .offset(x: position - 13, y: -10)
    }

    private enum Edge { case start, end }

    /// DragGesture locations are local to the 28 pt handle, not to the full
    /// timeline. Use the drag translation plus the captured range endpoint so
    /// the visual handle and the bound form value always describe one time.
    private func drag(in size: CGSize, edge: Edge) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let travel = max(1, size.width - 8)
                let delta = Double(value.translation.width / travel) * duration
                switch edge {
                case .start:
                    if startDragOrigin == nil { startDragOrigin = start }
                    start = min(max(0, (startDragOrigin ?? start) + delta), end - minimumLength)
                    onSeek(start)
                case .end:
                    if endDragOrigin == nil { endDragOrigin = end }
                    end = max(min(duration, (endDragOrigin ?? end) + delta), start + minimumLength)
                    onSeek(end)
                }
            }
            .onEnded { _ in
                startDragOrigin = nil
                endDragOrigin = nil
            }
    }
}

private func minuteSecondText(_ value: Double) -> String {
    let seconds = max(0, Int(exactly: value.rounded(.down)) ?? 0)
    if seconds >= 3_600 {
        return String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
    }
    return String(format: "%02d:%02d", seconds / 60, seconds % 60)
}
