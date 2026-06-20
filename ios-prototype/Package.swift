// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FreegoPrototype",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "FreegoPrototypeCore", targets: ["FreegoPrototypeCore"])
    ],
    targets: [
        .target(
            name: "FreegoPrototypeCore",
            resources: [.process("Fixtures")]
        ),
        .testTarget(
            name: "FreegoPrototypeCoreTests",
            dependencies: ["FreegoPrototypeCore"]
        )
    ]
)
