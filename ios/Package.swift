// swift-tools-version: 5.9
import PackageDescription

// Foundation-only logic can also be tested without an iOS simulator.
let package = Package(
    name: "HourCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "HourCore", targets: ["HourCore"])],
    targets: [
        .target(name: "HourCore", path: "Hour/Core"),
        .testTarget(name: "HourCoreTests", dependencies: ["HourCore"], path: "HourTests")
    ]
)
