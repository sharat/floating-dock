// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "FloatingDock",
    platforms: [.macOS(.v27)],
    targets: [
        .target(name: "DockCore"),
        .executableTarget(
            name: "FloatingDock",
            dependencies: ["DockCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "DockCoreTests", dependencies: ["DockCore"]),
    ]
)
