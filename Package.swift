// swift-tools-version: 6.0
// Jobsley: a curated job board. The Mac app is the curator's desk; the iPhone app is the board
// for everyone plus the same review queue for curators and moderators. Both talk to the Jobsley API.
import PackageDescription

let package = Package(
    name: "Jobsley",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "JobsleyKit", targets: ["JobsleyKit"]),
        .library(name: "JobsleyUI", targets: ["JobsleyUI"])
    ],
    targets: [
        // Models, the API client, Keychain, agent settings, the MCP server and the support-prompt rules.
        .target(name: "JobsleyKit"),
        // The Noticeboard theme, shared models for the board and the review queue, and shared views.
        .target(name: "JobsleyUI", dependencies: ["JobsleyKit"]),
        .testTarget(name: "JobsleyKitTests", dependencies: ["JobsleyKit"])
    ],
    swiftLanguageModes: [.v5]
)
