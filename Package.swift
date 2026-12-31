// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DJLightEngine",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "DJLightEngineCore", targets: ["DJLightEngineCore"]),
        .executable(name: "DJLightEngine", targets: ["DJLightEngineApp"]),
        .executable(name: "DJLightEngineSoak", targets: ["DJLightEngineSoak"]),
        .executable(name: "DJLightEngineMusicProbe", targets: ["DJLightEngineMusicProbe"])
    ],
    targets: [
        .target(
            name: "DJLightEngineCore",
            path: "Sources/DJLightEngineCore"
        ),
        .executableTarget(
            name: "DJLightEngineApp",
            dependencies: ["DJLightEngineCore"],
            path: "Sources/DJLightEngineApp"
        ),
        .executableTarget(
            name: "DJLightEngineSoak",
            dependencies: ["DJLightEngineCore"],
            path: "Sources/DJLightEngineSoak"
        ),
        .executableTarget(
            name: "DJLightEngineMusicProbe",
            dependencies: ["DJLightEngineCore"],
            path: "Sources/DJLightEngineMusicProbe"
        ),
        .testTarget(
            name: "DJLightEngineCoreTests",
            dependencies: ["DJLightEngineCore"],
            path: "Tests/DJLightEngineCoreTests"
        )
    ],
    swiftLanguageVersions: [.v5]
)