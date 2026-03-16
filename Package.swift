// swift-tools-version: 5.9
import PackageDescription

let package = Package(
            name: "Posta",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
    name: "Posta",
            path: "Sources",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
            ]
        ),
    ]
)
