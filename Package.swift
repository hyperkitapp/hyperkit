// swift-tools-version: 6.2
// Hyperkit: native chrome for LiveView apps, declared by the server.
// Interfaces: docs/interfaces.md
import PackageDescription

let package = Package(
    name: "Hyperkit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Hyperkit", targets: ["Hyperkit"]),
        // What an app's notification service extension links: small, and
        // nothing an extension may not call.
        .library(name: "HyperkitNotices", targets: ["HyperkitNotices"])
    ],
    targets: [
        // The one thing Swift cannot do for itself: catch what an Apple
        // framework raises.
        .target(name: "HyperkitCatch"),
        .target(name: "HyperkitNotices", swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(
            name: "Hyperkit",
            dependencies: ["HyperkitCatch", "HyperkitNotices"],
            // Stay in Swift 5 language mode for now: the WebPage migration
            // pass (main doc §12) is the right moment to adopt Swift 6
            // strict concurrency deliberately, not as a manifest side effect.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "HyperkitTests",
            dependencies: ["Hyperkit"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
