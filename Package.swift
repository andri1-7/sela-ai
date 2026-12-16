// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Sela",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .target(name: "SelaCore", dependencies: ["CSQLite"]),
        .testTarget(name: "SelaCoreTests", dependencies: ["SelaCore"])
    ]
)

#if os(macOS)
package.dependencies.append(.package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", exact: "1.1.1"))
package.targets.append(.executableTarget(name: "Sela", dependencies: [
    "SelaCore", .product(name: "WhisperKit", package: "argmax-oss-swift")
]))
package.targets.append(.testTarget(name: "SelaTests", dependencies: [
    "Sela", "SelaCore", .product(name: "WhisperKit", package: "argmax-oss-swift")
]))
#endif
