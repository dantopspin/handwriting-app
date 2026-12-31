// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HandwritingEngine",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "HandwritingEngine", targets: ["HandwritingEngine"])],
    targets: [
        .target(name: "HandwritingEngine"),
        .testTarget(name: "HandwritingEngineTests", dependencies: ["HandwritingEngine"]),
    ]
)
