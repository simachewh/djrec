// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "djrec",
    // Core Audio process taps (CATapDescription) require macOS 14.2+.
    platforms: [.macOS("14.2")],
    targets: [
        // Shared recording/conversion logic, used by both the CLI and the app.
        .target(
            name: "DJRecCore",
            path: "Sources/DJRecCore"
        ),
        // Command-line interface: `djrec list|record|convert`.
        .executableTarget(
            name: "djrec",
            dependencies: ["DJRecCore"],
            path: "Sources/djrec"
        ),
        // Small windowed app: pick an app, press Record.
        .executableTarget(
            name: "DJRecApp",
            dependencies: ["DJRecCore"],
            path: "Sources/DJRecApp"
        ),
    ]
)
