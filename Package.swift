// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Toolbelt",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ToolbeltCore"),
        .executableTarget(name: "Toolbelt", dependencies: ["ToolbeltCore"]),
        .testTarget(name: "ToolbeltCoreTests", dependencies: ["ToolbeltCore"]),
    ]
)
