// swift-tools-version:5.9
// Builds the extension's pure logic on its own so `swift test` can run it.
// The extension compiles the same sources through the Xcode project.
import PackageDescription

let package = Package(
    name: "PlainScreenSaverCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PlainScreenSaverCore", path: "PlainScreenSaverExtension/Core"),
        .testTarget(name: "PlainScreenSaverCoreTests", dependencies: ["PlainScreenSaverCore"], path: "Tests/PlainScreenSaverCoreTests"),
    ]
)
