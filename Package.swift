// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Halo",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Self-updates for builds distributed outside the App Store.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "Halo",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Halo",
            linkerSettings: [
                // Sparkle.framework is embedded in Halo.app/Contents/Frameworks by scripts/build-app.sh.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(name: "HaloTests", dependencies: ["Halo"], path: "Tests/HaloTests")
    ]
)
