// swift-tools-version:5.9
// Pure Swift logic for EDITH: no UIKit, no CoreMotion, no AVFoundation.
// Its tests run with `swift test` on the CI Mac in seconds, before the device build.
import PackageDescription

let package = Package(
    name: "EdithCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "EdithCore", targets: ["EdithCore"]),
    ],
    targets: [
        .target(name: "EdithCore"),
        .testTarget(name: "EdithCoreTests", dependencies: ["EdithCore"]),
    ]
)
