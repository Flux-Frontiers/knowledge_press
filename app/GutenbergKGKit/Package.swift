// swift-tools-version: 6.0
// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
import PackageDescription

// iOS 18 / macOS 14 are the deployment floors so the thin client still builds
// on current systems; the Foundation Models path is gated to 26 at the call
// site (see Synthesis/OnDeviceSynthesis.swift) rather than raised here, and
// Private Cloud Compute to 27 (see Synthesis/PrivateCloudSynthesis.swift).
let package = Package(
    name: "GutenbergKGKit",
    platforms: [.macOS(.v14), .iOS(.v18)],
    products: [
        .library(name: "GutenbergKGKit", targets: ["GutenbergKGKit"]),
        .library(name: "KnowledgePressUI", targets: ["KnowledgePressUI"]),
        .library(name: "NativeForest", targets: ["NativeForest"]),
        .executable(name: "KnowledgePress", targets: ["KnowledgePress"]),
    ],
    targets: [
        .target(name: "GutenbergKGKit"),
        // Shared SwiftUI. Both shells — the macOS executable below and the
        // iOS app target in app/ios — build their window from this.
        // Resources/AppIcon-1024.png is rendered from app/icon/press-seal.svg
        // and copied here so SplashView.swift can show it without depending
        // on either app target.
        .target(
            name: "KnowledgePressUI",
            dependencies: [
                "GutenbergKGKit",
                "NativeForest",
            ],
            resources: [.copy("Resources")]),
        // The forest drawn with Metal, for the Forest tab on a Mac and an
        // iPad. app/ForestViewer and app/ForestPad are its developer shells.
        .target(
            name: "NativeForest", resources: [.process("Shaders.metal"), .copy("Fonts"), .copy("DroneCast.bin")],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "KnowledgePress", dependencies: ["KnowledgePressUI"]),
        .testTarget(
            name: "GutenbergKGKitTests",
            // KnowledgePressUI too, so AppModel is testable. It carries the
            // worker-connection state, which is ordinary logic that regresses
            // silently -- a URL that stops persisting looks identical to one
            // that persists until you relaunch.
            dependencies: [
                "GutenbergKGKit", "KnowledgePressUI",
                "NativeForest",
            ],
            // The real bge-small vocabulary and the tokens Python's
            // BertTokenizer produces from it — see TokenizerParityTests.
            resources: [.copy("Fixtures")]),
    ]
)
