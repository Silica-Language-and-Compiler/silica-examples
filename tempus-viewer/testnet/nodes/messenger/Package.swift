// swift-tools-version:6.0
// TEST ONLY: the test network's messenger (requirement 18.9.4), an edge built on BEES's Swift library (TempusNode).
// BEES_ROOT is the project-bees checkout or snapshot to build against (default: testnet/.deps/project-bees); it needs
// BEES main 2d2b81a or later (ServedRequest.peerId and peerType).
import PackageDescription
import Foundation

let env = ProcessInfo.processInfo.environment
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let beesRoot = env["BEES_ROOT"] ?? here.appendingPathComponent("../../.deps/project-bees").standardized.path

let package = Package(
    name: "messenger",
    platforms: [.macOS("26.0")],
    dependencies: [.package(name: "TempusClient", path: beesRoot + "/example_tempus_clients/swift")],
    targets: [
        .executableTarget(name: "messenger", dependencies: [.product(name: "TempusClient", package: "TempusClient"),
                                                            .product(name: "TempusNode", package: "TempusClient")],
                          path: "Sources/messenger", swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
