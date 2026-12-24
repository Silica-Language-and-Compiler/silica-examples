// swift-tools-version:6.0
// TEST ONLY (requirement 18.9.4): a TEMPUS edge that sends the viewer one message, for test_flows.py. Its pass is
// signed by tools/test-pass/test_pass.py with the test network's producer key, so it lives outside the viewer's build.
import PackageDescription
import Foundation

let env = ProcessInfo.processInfo.environment
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let beesRoot = env["BEES_ROOT"] ?? here.appendingPathComponent("../../../.deps/project-bees").standardized.path

let package = Package(
    name: "test-sender",
    platforms: [.macOS("26.0")],
    dependencies: [.package(name: "TempusClient", path: beesRoot + "/example_tempus_clients/swift")],
    targets: [
        .executableTarget(name: "test-sender", dependencies: [.product(name: "TempusClient", package: "TempusClient")],
                          path: "Sources/test-sender", swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
