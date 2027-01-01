// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Peakmon",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PeakmonBridge", type: .static, targets: ["PeakmonBridge"])
    ],
    targets: [
        .target(
            name: "PeakmonMetrics", path: "platform/macos/PeakmonMetrics",
            linkerSettings: [.linkedLibrary("sqlite3")]),
        .target(
            name: "PeakmonSensors", dependencies: ["PeakmonMetrics"],
            path: "platform/macos/PeakmonSensors"),
        .systemLibrary(name: "CPeakmon", path: "bridge/apple/include"),
        .target(
            name: "PeakmonBridge",
            dependencies: ["CPeakmon", "PeakmonMetrics", "PeakmonSensors"],
            path: "platform/macos/PeakmonBridge"
        ),
        .testTarget(
            name: "PeakmonHistoryTests",
            dependencies: ["PeakmonMetrics"],
            path: "tests/metrics"
        ),
        .testTarget(
            name: "PeakmonSensorsTests",
            dependencies: ["PeakmonSensors", "PeakmonMetrics"],
            path: "tests/macos"
        ),
    ]
)
