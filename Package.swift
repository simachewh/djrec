// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "djrec",
    // Core Audio process taps (CATapDescription) require macOS 14.2+.
    platforms: [.macOS("14.2")],
    targets: [
        .executableTarget(
            name: "djrec",
            path: "Sources/djrec"
        )
    ]
)
