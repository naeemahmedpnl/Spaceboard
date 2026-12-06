// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Spaceboard",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Spaceboard", targets: ["Spaceboard"]),
    ],
    targets: [
        .target(name: "SpaceboardCore"),
        .executableTarget(name: "Spaceboard", dependencies: ["SpaceboardCore"]),
    ]
)
