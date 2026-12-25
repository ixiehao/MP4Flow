// swift-tools-version: 5.9
import PackageDescription
import Foundation

let playerPath = ProcessInfo.processInfo.environment["MP4FLOW_NEXTFRAMEPLAYER_PATH"].flatMap { $0.isEmpty ? nil : $0 }
let playerDependencies: [Package.Dependency] = playerPath.map { [.package(path: $0)] } ?? []
let playerTargets: [Target.Dependency] = playerPath.map {
    [.product(name: "NextFramePlayerKit", package: URL(fileURLWithPath: $0).standardizedFileURL.lastPathComponent)]
} ?? []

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
            dependencies: ["FastConvert"]
        )
    ]
)
