// swift-tools-version: 5.9
import PackageDescription
import Foundation

let playerPath = ProcessInfo.processInfo.environment["MP4FLOW_NEXTFRAMEPLAYER_PATH"].flatMap { $0.isEmpty ? nil : $0 }
let disablePlayer = ProcessInfo.processInfo.environment["MP4FLOW_DISABLE_NEXTFRAMEPLAYER"] == "1"
let playerDependency: Package.Dependency = playerPath.map { .package(path: $0) }
    ?? .package(url: "https://github.com/ixiehao/NextFramePlayer.git", revision: "1951fbce7e7502d63e89b4f0ef4404fec0188a58")
let playerPackage = playerPath.map { URL(fileURLWithPath: $0).standardizedFileURL.lastPathComponent } ?? "NextFramePlayer"
let playerDependencies = disablePlayer ? [] : [playerDependency]
let playerTargets: [Target.Dependency] = disablePlayer ? [] : [.product(name: "NextFramePlayerKit", package: playerPackage)]

let compatibilitySettings: [SwiftSetting] = !disablePlayer && ProcessInfo.processInfo.environment["NFP_ENABLE_LIBMPV"] == "1"
    ? [.define("NFP_LIBMPV_COMPATIBILITY")] : []

let package = Package(
    name: "MP4Flow",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MP4Flow", targets: ["FastConvert"])],
    dependencies: playerDependencies,
    targets: [
        .target(name: "MediaPlayback", path: "Vendor/MediaPlayback/Sources"),
        .executableTarget(
            name: "FastConvert",
            dependencies: ["MediaPlayback"] + playerTargets,
            resources: [.copy("Resources/TablerOutline")],
            swiftSettings: compatibilitySettings
        ),
        .testTarget(
            name: "FastConvertTests",
            dependencies: ["FastConvert"] + playerTargets,
            swiftSettings: compatibilitySettings
        )
    ]
)
