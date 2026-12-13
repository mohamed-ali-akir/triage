// swift-tools-version: 6.0
// The core of the iOS application, split by layer. A target only sees the targets it declares:
// the dependency rule of the hexagonal architecture is enforced by the compiler.
import PackageDescription

let package = Package(
    name: "TriageKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(
            name: "TriageKit",
            targets: ["TriageDomain", "TriageApplication", "TriageHTTP", "TriagePresentation"]
        ),
        .library(name: "TriageTestSupport", targets: ["TriageTestSupport"]),
    ],
    targets: [
        // Entities and business errors. Depends on nothing.
        .target(name: "TriageDomain"),
        // Use cases and the ports they need (outbound interfaces).
        .target(name: "TriageApplication", dependencies: ["TriageDomain"]),
        // Outbound adapter: the REST API of Triage, behind a small HTTPClient port.
        .target(name: "TriageHTTP", dependencies: ["TriageApplication", "TriageDomain"]),
        // Inbound adapter without SwiftUI: the state and the actions of each screen.
        .target(name: "TriagePresentation", dependencies: ["TriageApplication", "TriageDomain"]),
        // In-memory fakes of the ports, shared by the tests.
        .target(name: "TriageTestSupport", dependencies: ["TriageApplication", "TriageDomain"]),

        .testTarget(name: "TriageDomainTests", dependencies: ["TriageDomain"]),
        .testTarget(name: "TriageApplicationTests", dependencies: ["TriageApplication", "TriageDomain", "TriageTestSupport"]),
        .testTarget(name: "TriageHTTPTests", dependencies: ["TriageHTTP", "TriageApplication", "TriageDomain", "TriageTestSupport"]),
        .testTarget(
            name: "TriagePresentationTests",
            dependencies: ["TriagePresentation", "TriageApplication", "TriageDomain", "TriageTestSupport"]
        ),
    ]
)
