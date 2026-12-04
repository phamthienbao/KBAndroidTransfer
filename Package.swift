// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KBAndroidTransfer",
    // EXTERNAL: scripts/build-deps.sh builds libmtp and libusb for this same minimum;
    // change both together. Homebrew's bottles only suit local debug builds.
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(
            name: "CLibMTP",
            pkgConfig: "libmtp",
            providers: [.brew(["libmtp"])]
        ),
        .systemLibrary(
            name: "CLibUSB",
            pkgConfig: "libusb-1.0",
            providers: [.brew(["libusb"])]
        ),
        .executableTarget(
            name: "KBAndroidTransfer",
            dependencies: ["CLibMTP", "CLibUSB"]
        ),
    ]
)
