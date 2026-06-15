// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TravellingPrototype",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "TravellingPrototypeCore", targets: ["TravellingPrototypeCore"])
    ],
    targets: [
        .target(
            name: "TravellingPrototypeCore",
            resources: [.process("Fixtures")]
        ),
        .testTarget(
            name: "TravellingPrototypeCoreTests",
            dependencies: ["TravellingPrototypeCore"]
        )
    ]
)
