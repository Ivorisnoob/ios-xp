// swift-tools-version:6.1
import PackageDescription

// LiveKit bridge for voice chats (see src/features/LiveKitVoice.x and scripts/build-livekit.sh).
let package = Package(
    name: "AALiveKit",
    platforms: [.iOS(.v13)],
    products: [
        .library(name: "AALiveKit", type: .dynamic, targets: ["AALiveKit"]),
    ],
    dependencies: [
        // Pinned to 2.19.0: the last release on swift-tools-version 6.1 (Xcode 16.3).
        // 2.20+ requires tools 6.2 / Xcode 26, which does not run on macOS 15.
        .package(url: "https://github.com/livekit/client-sdk-swift.git", exact: "2.19.0"),
    ],
    targets: [
        .target(
            name: "AALiveKit",
            dependencies: [.product(name: "LiveKit", package: "client-sdk-swift")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
