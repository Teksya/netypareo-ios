// swift-tools-version: 6.2
// Tout ce qui n'a pas d'interface : modèles, lecture du flux iCal et des pages NetYParéo, comparaison des plannings.
// Se teste sous Linux et macOS : `swift test`.
import PackageDescription

let package = Package(
    name: "NetypareoKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "NetypareoKit", targets: ["NetypareoKit"]),
    ],
    dependencies: [
        // Lecture des pages HTML (équivalent du paquet `html` de Dart).
        .package(url: "https://github.com/scinfu/SwiftSoup", from: "2.8.0"),
    ],
    targets: [
        .target(name: "NetypareoKit", dependencies: ["SwiftSoup"]),
        .testTarget(name: "NetypareoKitTests", dependencies: ["NetypareoKit"]),
    ]
)
