// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CommentaryCore",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [.library(name: "CommentaryCore", targets: ["CommentaryCore"])],
    targets: [
        .target(name: "CommentaryCore", resources: [.process("Resources")]),
        .testTarget(name: "CommentaryCoreTests", dependencies: ["CommentaryCore"]),
    ]
)
