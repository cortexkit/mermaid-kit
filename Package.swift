// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MermaidKit",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "MermaidKit", targets: ["MermaidKit"])],
    targets: [
        .binaryTarget(name: "MermaidCore", path: "MermaidCore.xcframework"),
        .target(name: "MermaidKit", dependencies: [
            .target(name: "MermaidCore", condition: .when(platforms: [.iOS])),
        ], linkerSettings: [
            // The MermaidCore archive references both frameworks even in a host without a UI.
            .linkedFramework("UIKit", .when(platforms: [.iOS])),
            .linkedFramework("QuartzCore", .when(platforms: [.iOS])),
        ]),
        .testTarget(name: "MermaidKitTests", dependencies: ["MermaidKit"], resources: [.copy("Fixtures/trial")]),
    ]
)
