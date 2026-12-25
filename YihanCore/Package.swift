// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "YihanCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "YihanCore", targets: ["YihanCore"]),
        .executable(name: "yihan-verify", targets: ["YihanVerify"])
    ],
    targets: [
        .target(name: "YihanCore", path: "Sources/YihanCore"),
        .executableTarget(
            name: "YihanVerify",
            dependencies: ["YihanCore"],
            path: "Sources/YihanVerify"
        )
    ]
)
