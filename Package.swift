// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "WorkspaceManager",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WorkspaceCore", targets: ["WorkspaceCore"]),
        .executable(name: "WorkspaceMenuBar", targets: ["WorkspaceMenuBar"]),
        .executable(name: "WorkspaceSwitcherHelper", targets: ["WorkspaceSwitcherHelper"]),
        .executable(name: "WorkspaceCoreUnitTests", targets: ["WorkspaceCoreUnitTests"])
    ],
    targets: [
        .target(name: "WorkspaceCore"),
        .executableTarget(
            name: "WorkspaceMenuBar",
            dependencies: ["WorkspaceCore"]
        ),
        .executableTarget(name: "WorkspaceSwitcherHelper"),
        .executableTarget(
            name: "WorkspaceCoreUnitTests",
            dependencies: ["WorkspaceCore"],
            path: "Tests/WorkspaceCoreUnitTests"
        )
    ]
)
