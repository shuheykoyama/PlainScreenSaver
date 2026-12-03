// swift-tools-version:5.9
// Builds the extension's pure logic on its own so `swift test` can run it.
// The extension compiles the same sources through the Xcode project.
import PackageDescription

let package = Package(
    name: "PlainSaverCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PlainSaverCore", path: "PlainSaverExtension/Core"),
        .testTarget(name: "PlainSaverCoreTests", dependencies: ["PlainSaverCore"], path: "Tests/PlainSaverCoreTests"),
    ]
)
