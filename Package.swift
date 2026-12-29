// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClipVault",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ClipVault", targets: ["ClipVault"])
    ],
    targets: [
        .target(
            name: "ClipVaultCore",
            path: "Sources/ClipVaultCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreServices"),
                .linkedFramework("ImageIO")
            ]
        ),
        .executableTarget(
            name: "ClipVault",
            dependencies: ["ClipVaultCore"],
            path: "Sources/ClipVault",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .testTarget(
            name: "ClipVaultCoreTests",
            dependencies: ["ClipVaultCore"],
            path: "Tests/ClipVaultCoreTests"
        )
    ]
)
