// swift-tools-version:6.2
import PackageDescription

// LiveKit bridge for voice chats (see src/features/LiveKitVoice.x and scripts/build-livekit.sh).
let package = Package(
    name: "AALiveKit",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "AALiveKit", type: .dynamic, targets: ["AALiveKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/livekit/client-sdk-swift.git", exact: "2.21.0"),
    ],
    targets: [
        .target(
            name: "AALiveKit",
            dependencies: [.product(name: "LiveKit", package: "client-sdk-swift")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
