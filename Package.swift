// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "moodle-mcp",
    platforms: [.macOS("27.3")],
    targets: [
        .target(name: "MoodleMCPCore"),
        .executableTarget(
            name: "moodle-mcp",
            dependencies: ["MoodleMCPCore"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist",
                ])
            ]
        ),
        .testTarget(
            name: "MoodleMCPCoreTests",
            dependencies: ["MoodleMCPCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
