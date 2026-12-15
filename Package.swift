// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacNetTool",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MacNetTool",
            path: "Sources/MacNetTool",
            linkerSettings: [
                .linkedFramework("CoreWLAN"),
                .linkedFramework("CoreLocation"),
                .linkedFramework("SystemConfiguration"),
            ]
        )
    ]
)
