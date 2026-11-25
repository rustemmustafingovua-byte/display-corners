// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DisplayCorners",
    platforms: [.macOS(.v12)],
    products: [
        .executable(name: "DisplayCorners", targets: ["DisplayCorners"])
    ],
    targets: [
        .executableTarget(
            name: "DisplayCorners",
            path: "Sources/DisplayCorners"
        )
    ]
)
