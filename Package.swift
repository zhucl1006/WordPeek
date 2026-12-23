// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WordPeek",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "WordPeekCore",
            targets: ["WordPeekCore"]
        ),
        .executable(
            name: "WordPeek",
            targets: ["WordPeek"]
        )
    ],
    targets: [
        .target(
            name: "WordPeekCore",
            path: "Sources/WordPeekCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "WordPeek",
            dependencies: ["WordPeekCore"],
            path: "Sources/WordPeek",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreServices")
            ]
        ),
        .testTarget(
            name: "WordPeekCoreTests",
            dependencies: ["WordPeekCore"],
            path: "Tests/WordPeekCoreTests"
        )
    ]
)
