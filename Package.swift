// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Jarvis",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Jarvis", targets: ["Jarvis"]),
    ],
    targets: [
        // Pure logic (text diffing, transcript assembly, hotkey gesture, wake/stop
        // phrases, voice matching): unit checked by `make test`.
        .target(name: "JarvisCore"),
        // sherpa-onnx C API (on-device speaker verification). Run `make voiceid` first.
        .systemLibrary(name: "CSherpaOnnx", path: "Sources/CSherpaOnnx"),
        // The menu-bar app: audio, speech, hotkey, typing, UI.
        .executableTarget(
            name: "Jarvis",
            dependencies: ["JarvisCore", "CSherpaOnnx"],
            linkerSettings: [
                .linkedFramework("Speech"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement"),
                .unsafeFlags([
                    "-L\(Context.packageDirectory)/vendor/sherpa/lib",
                    // Bundled app: dylibs live in Jarvis.app/Contents/Frameworks.
                    "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                ]),
            ]
        ),
        // Unit checks for JarvisCore as a plain executable (`make test`), so they run
        // with just the Command Line Tools: no Xcode or test-framework macros needed.
        .executableTarget(name: "JarvisCoreChecks", dependencies: ["JarvisCore"]),
    ],
    swiftLanguageModes: [.v5]
)
