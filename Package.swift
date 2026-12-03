// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BatteryAlert",
    platforms: [.macOS(.v13)],
    targets: [
        // Pure alert logic, no AppKit, so it can be unit tested.
        .target(name: "BatteryAlertCore"),
        .executableTarget(
            name: "BatteryAlert",
            dependencies: ["BatteryAlertCore"],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .testTarget(name: "BatteryAlertCoreTests", dependencies: ["BatteryAlertCore"]),
    ]
)
