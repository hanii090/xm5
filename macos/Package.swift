// swift-tools-version: 6.0
// The native macOS app. Build it with `scripts/macos.sh run` (or `app` for a
// release build): the script first compiles the shared Rust protocol core and
// generates its Swift bindings into Generated/.
import PackageDescription

let package = Package(
    name: "XM5",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "XM5CoreFFI", path: "Generated/XM5CoreFFI.xcframework"),
        .target(name: "XM5Core", dependencies: ["XM5CoreFFI"], path: "Generated/XM5Core"),
        .executableTarget(
            name: "XM5",
            dependencies: ["XM5Core"],
            resources: [.process("Resources")],
            linkerSettings: [.linkedFramework("IOBluetooth")]
        ),
        .testTarget(name: "XM5Tests", dependencies: ["XM5"]),
    ],
    swiftLanguageModes: [.v5]
)
