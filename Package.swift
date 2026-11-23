// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "GlassLock",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "GlassLock", path: "Sources/GlassLock"),
    ]
)
