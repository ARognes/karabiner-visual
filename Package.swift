// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "KarabinerVisual",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "KarabinerVisual", targets: ["KarabinerVisual"])],
    targets: [
        .target(name: "BindingCore"),
        .executableTarget(name: "KarabinerVisual", dependencies: ["BindingCore"]),
        .testTarget(name: "BindingCoreTests", dependencies: ["BindingCore"])
    ],
    swiftLanguageModes: [.v5]
)
