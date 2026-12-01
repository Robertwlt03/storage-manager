// swift-tools-version:6.4
// Storage Manager: a native macOS app that shows where disk space goes.
//
// Start:  swift-app-bundler build, then open "build/Storage Manager.app"; swift test runs the tests
// Needs:  Swift 6.4 (Xcode 27), macOS 27
import PackageDescription

let package = Package(
    name: "StorageManager",
    platforms: [.macOS(.v27)],
    dependencies: [
        .package(url: "https://github.com/Robertwlt03/file-tree-kit", exact: "0.1.0"),
        .package(url: "https://github.com/Robertwlt03/swiftui-sunburst", exact: "0.1.0"),
    ],
    targets: [
        .executableTarget(
            name: "StorageManager",
            dependencies: [
                .product(name: "FileTreeKit", package: "file-tree-kit"),
                .product(name: "SunburstChart", package: "swiftui-sunburst"),
            ],
            // Code runs on the main actor unless it says otherwise; the scan says `nonisolated`.
            swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "StorageManagerTests", dependencies: ["StorageManager"]),
    ],
    swiftLanguageModes: [.v6]
)
