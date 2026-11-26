// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Jarvis",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Jarvis", targets: ["Jarvis"]),
    ],
    targets: [
        // Pure logic (text diffing, transcript assembly, hotkey gesture) — unit tested.
        .target(name: "JarvisCore"),
        // The menu-bar app: audio, speech, hotkey, typing, UI.
        .executableTarget(
            name: "Jarvis",
            dependencies: ["JarvisCore"],
            linkerSettings: [
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        // Unit checks for JarvisCore as a plain executable (`make test`), so they run
        // with just the Command Line Tools: no Xcode or test-framework macros needed.
        .executableTarget(name: "JarvisCoreChecks", dependencies: ["JarvisCore"]),
    ],
    swiftLanguageModes: [.v5]
)
