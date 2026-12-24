// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MP4Flow",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MP4Flow", targets: ["FastConvert"])],
    targets: [
        .target(name: "MediaPlayback", path: "Vendor/MediaPlayback/Sources"),
        .executableTarget(
            name: "FastConvert",
            dependencies: ["MediaPlayback"],
            resources: [.copy("Resources/TablerOutline")]
        ),
        .testTarget(
            name: "FastConvertTests",
            dependencies: ["FastConvert"]
        )
    ]
)
