// swift-tools-version:5.9
// IdleEngine: a presentation-free, data-driven idle tycoon economy engine.
// Foundation only, so it can be reused by other Catch-All Creations idle games
// and unit tested with `swift test` on macOS or Linux.
import PackageDescription

let package = Package(
    name: "IdleEngine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "IdleEngine", targets: ["IdleEngine"])
    ],
    targets: [
        .target(name: "IdleEngine"),
        .testTarget(
            name: "IdleEngineTests",
            dependencies: ["IdleEngine"]
        )
    ]
)
