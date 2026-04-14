// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "MacCacheCleaner",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacCacheCleaner", targets: ["MacCacheCleaner"])
    ],
    targets: [
        .executableTarget(
            name: "MacCacheCleaner",
            path: "Sources/MacCacheCleaner"
        ),
        .testTarget(
            name: "MacCacheCleanerTests",
            dependencies: ["MacCacheCleaner"],
            path: "Tests/MacCacheCleanerTests",
            swiftSettings: [
                .unsafeFlags([
                    "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    "-plugin-path", "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
                ], .when(platforms: [.macOS]))
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    "-framework", "Testing",
                    "-Xlinker", "-rpath",
                    "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
                ], .when(platforms: [.macOS]))
            ]
        )
    ]
)
