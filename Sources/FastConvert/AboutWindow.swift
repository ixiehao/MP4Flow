import AppKit
import SwiftUI
#if NFP_LIBMPV_COMPATIBILITY
import NextFramePlayerKit
#endif

@MainActor
final class AboutWindow: NSWindow {
    private let hosting: NSHostingView<AboutView>

    init(language: AppLanguage) {
        hosting = NSHostingView(rootView: AboutView(language: language))
        super.init(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        contentView = hosting
        setContentSize(hosting.fittingSize)
        center()
        title = language.text("关于 MP4Flow")
    }

    func update(language: AppLanguage) {
        guard hosting.rootView.language != language else { return }
        hosting.rootView = AboutView(language: language)
        title = language.text("关于 MP4Flow")
    }
}

private struct AboutView: View {
    let language: AppLanguage
    @State private var showingLicenses = false
    @State private var copiedAt: Date?

    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("MP4Flow")
                    .font(.system(size: 24, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if let version, !version.isEmpty {
                    versionRow(version)
                }
            }

            Text(language.text("about.description"))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                Link(language.text("about.website"), destination: ProjectLinks.website(for: language))
                Link(language.text("about.source"), destination: ProjectLinks.repository)
                Link(language.text("about.reportIssue"), destination: ProjectLinks.issues)
            }

            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Text(language.text("about.developer"))
                        .foregroundStyle(.secondary)
                    Link("ixiehao", destination: ProjectLinks.developer)
                }
                Button(language.text("about.licenses")) { showingLicenses = true }
                    .buttonStyle(.link)
            }
            .font(.caption)
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .frame(width: 390, height: 248)
        .environment(\.locale, language.locale)
        .sheet(isPresented: $showingLicenses) { AboutLicensesView(language: language) }
    }

    private func versionRow(_ version: String) -> some View {
        let distinctBuild = build.flatMap { $0.isEmpty || $0 == version ? nil : $0 }
        let label = distinctBuild.map { language.format("about.versionBuild", arguments: [version, $0]) }
            ?? language.format("about.version", arguments: [version])
        return HStack(spacing: 8) {
            Text(label)
                .foregroundStyle(.secondary)
            Button {
                let value = distinctBuild.map { "MP4Flow \(version) (\($0))" } ?? "MP4Flow \(version)"
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                if pasteboard.setString(value, forType: .string) { copiedAt = .now }
            } label: {
                ZStack {
                    Text(language.text("about.copyVersion")).opacity(copiedAt == nil ? 1 : 0)
                    Text(language.text("about.copied")).opacity(copiedAt == nil ? 0 : 1)
                }
            }
            .controlSize(.small)
            .accessibilityLabel(language.text("about.copyVersion"))
            .accessibilityValue(copiedAt == nil ? "" : language.text("about.copied"))
        }
        .task(id: copiedAt) {
            if copiedAt != nil, (try? await Task.sleep(for: .seconds(2))) != nil {
                copiedAt = nil
            }
        }
    }
}

private struct AboutLicensesView: View {
    let language: AppLanguage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.text("about.licenses"))
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    license("MP4Flow · MIT", resource: "MP4Flow-LICENSE")
                    license("MediaPlayback · MIT", resource: "MediaPlayback-LICENSE")
                    license("Tabler Icons Outline · MIT", resource: "Tabler-Icons-LICENSE")
                    if Bundle.main.url(forResource: "NextFramePlayerKit-build", withExtension: "json") != nil {
                        license("NextFramePlayerKit · MIT", resource: "NextFramePlayer-LICENSE")
                        license("NextFramePlayerKit / MediaPlayback · MIT", resource: "NextFramePlayer-MediaPlayback-LICENSE")
                        license("NextFramePlayerKit / Tabler Icons · MIT", resource: "NextFramePlayer-Tabler-LICENSE")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FFmpeg / ffprobe").font(.headline)
                        Text(language.text("about.ffmpegLicense")).foregroundStyle(.secondary)
                    #if NFP_LIBMPV_COMPATIBILITY
                    Text(language.text("compat.engine.license"))
                        .foregroundStyle(.secondary)
                    if let directory = Bundle.main.resourceURL?.appendingPathComponent("G0Distribution"),
                       FileManager.default.fileExists(atPath: directory.path) {
                        Button(language.text("compat.engine.licenses")) { NSWorkspace.shared.activateFileViewerSelecting([directory]) }
                            .buttonStyle(.link)
                    }
                    Link(language.text("compat.engine.source"), destination: MP4FlowCompatibilityEngine.sourceURL)
                    #endif
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(language.text("about.close")) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.callout)
        .padding(22)
        .frame(width: 420, height: 320)
    }

    private func license(_ title: String, resource: String) -> some View {
        DisclosureGroup {
            if let url = Bundle.main.url(forResource: resource, withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                Text(verbatim: text)
                    .textSelection(.enabled)
                    .padding(.vertical, 6)
            } else {
                Text(language.text("about.licenseUnavailable"))
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(title).font(.headline)
        }
    }
}
