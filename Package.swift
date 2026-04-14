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
        )
    ]
)
