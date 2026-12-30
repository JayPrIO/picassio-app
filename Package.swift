// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Picassio",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "PicassioKit"),
        .executableTarget(name: "Picassio", dependencies: ["PicassioKit"]),
        .testTarget(name: "PicassioKitTests", dependencies: ["PicassioKit"]),
        .testTarget(name: "PicassioTests", dependencies: ["Picassio", "PicassioKit"]),
    ]
)
