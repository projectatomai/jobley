// swift-tools-version: 6.0
// Jobley: a curated job board. The Mac app is the curator's desk; the iPhone app is the board
// for everyone plus the same review queue for curators and moderators. Both talk to the Jobley API.
import PackageDescription

let package = Package(
    name: "Jobley",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "JobleyKit", targets: ["JobleyKit"]),
        .library(name: "JobleyUI", targets: ["JobleyUI"])
    ],
    targets: [
        // Models, the API client, Keychain, agent settings, the MCP server and the support-prompt rules.
        .target(name: "JobleyKit"),
        // The Noticeboard theme, shared models for the board and the review queue, and shared views.
        .target(name: "JobleyUI", dependencies: ["JobleyKit"]),
        .testTarget(name: "JobleyKitTests", dependencies: ["JobleyKit"])
    ],
    swiftLanguageModes: [.v5]
)
