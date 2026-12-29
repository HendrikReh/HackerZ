// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HackerZ",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "HackerZ", targets: ["HackerZ"]),
        .executable(name: "hackerz-sim", targets: ["hackerz-sim"]),
    ],
    targets: [
        // Rules only. No UI, no files, no clock.
        .target(name: "HackerZCore"),
        // What a player can tell the game, and which key, mouse button or controller button says it. No UI either.
        .target(name: "HackerZControls"),
        // Record 026, the small jobs and the leads: texts, networks and the scripted players that prove they can be won.
        .target(name: "HackerZContent", dependencies: ["HackerZCore", "HackerZControls"], resources: [.copy("Record026"), .copy("Jobs"), .copy("Leads"), .copy("Practice")]),
        .executableTarget(
            name: "HackerZ",
            dependencies: ["HackerZCore", "HackerZContent", "HackerZControls"],
            resources: [.copy("Resources/Flat"), .copy("Resources/Models"), .copy("Resources/Textures"), .copy("Resources/Voices")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .executableTarget(name: "hackerz-sim", dependencies: ["HackerZCore", "HackerZContent"]),
        .testTarget(name: "HackerZCoreTests", dependencies: ["HackerZCore"]),
        .testTarget(name: "HackerZControlsTests", dependencies: ["HackerZControls"]),
        .testTarget(name: "HackerZContentTests", dependencies: ["HackerZCore", "HackerZContent", "HackerZControls"]),
    ]
)
