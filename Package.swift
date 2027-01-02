// swift-tools-version: 5.9
import PackageDescription
import Foundation

let clipGlancePath = ProcessInfo.processInfo.environment["MP4FLOW_CLIPGLANCE_PATH"].flatMap { $0.isEmpty ? nil : $0 }
let legacyPlayerPath = ProcessInfo.processInfo.environment["MP4FLOW_NEXTFRAMEPLAYER_PATH"].flatMap { $0.isEmpty ? nil : $0 }
let playerPath = clipGlancePath ?? legacyPlayerPath
let playerProduct = clipGlancePath == nil && legacyPlayerPath != nil ? "NextFramePlayerKit" : "ClipGlanceKit"
let disablePlayer = ProcessInfo.processInfo.environment["MP4FLOW_DISABLE_NEXTFRAMEPLAYER"] == "1"
let playerDependency: Package.Dependency = playerPath.map { .package(path: $0) }
    ?? .package(url: "https://github.com/ixiehao/ClipGlance.git", revision: "92baea2e2f44f698a836cbd85bd1483eeab93bb3")
let playerPackage = playerPath.map { URL(fileURLWithPath: $0).standardizedFileURL.lastPathComponent } ?? "ClipGlance"
let playerDependencies = disablePlayer ? [] : [playerDependency]
let playerTargets: [Target.Dependency] = disablePlayer ? [] : [.product(name: playerProduct, package: playerPackage)]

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
            resources: [.copy("Resources/TablerOutline")]
        ),
        .testTarget(
            name: "FastConvertTests",
            dependencies: ["FastConvert"] + playerTargets
        )
    ]
)
