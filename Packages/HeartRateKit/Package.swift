// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HeartRateKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "HeartRateKit", targets: ["HeartRateKit"])],
    targets: [
        .target(name: "HeartRateKit"),
        .testTarget(name: "HeartRateKitTests", dependencies: ["HeartRateKit"]),
    ],
    swiftLanguageModes: [.v6]
)
