// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Kanten",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "KantenCore"),
        .executableTarget(name: "Kanten", dependencies: ["KantenCore"]),
        .testTarget(name: "KantenCoreTests", dependencies: ["KantenCore"]),
    ]
)
