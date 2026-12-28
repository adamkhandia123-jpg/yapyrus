// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Yapyrus",
    platforms: [.macOS(.v14)],
    dependencies: [
        // No traits: speech recognition only, which also leaves out its prebuilt binary.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8", traits: [])
    ],
    targets: [
        .executableTarget(name: "Yapyrus",
                          dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
                          path: "Sources/Yapyrus"),
        .testTarget(name: "YapyrusTests", dependencies: ["Yapyrus"], path: "Tests/YapyrusTests"),
    ],
    swiftLanguageModes: [.v5]
)
