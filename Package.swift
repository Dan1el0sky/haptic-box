// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HapticBox",
    platforms: [.iOS(.v17)],
    products: [.library(name: "HapticBox", targets: ["HapticBox"])],
    targets: [.target(name: "HapticBox", path: "Sources/HapticBox")]
)
