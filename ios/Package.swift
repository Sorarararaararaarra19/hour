// swift-tools-version: 5.9
import PackageDescription

// Foundation-only logic can also be tested without an iOS simulator.
let package = Package(
    name: "HourCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "HourCore", targets: ["HourCore"])],
    targets: [
        .target(name: "HourCore", path: "Hour",
                exclude: ["Assets.xcassets", "Resources", "Calendar", "Memory", "Settings", "Wish", "Cloud",
                          "HourApp.swift", "HourTheme.swift", "ContentView.swift", "EventStore.swift", "Hour.entitlements", "Info.plist"],
                sources: ["Models", "Storage"]),
        .testTarget(name: "HourCoreTests", dependencies: ["HourCore"], path: "HourTests")
    ]
)
