// swift-tools-version:5.9
import PackageDescription
let package = Package(
  name: "XKeyEngine",
  platforms: [.macOS(.v13)],
  targets: [
    .target(name: "XKey", path: "Sources/XKey", swiftSettings: [.unsafeFlags(["-suppress-warnings", "-enable-testing"])]),
    .executableTarget(name: "xkeycheck", dependencies: ["XKey"], path: "Sources/xkeycheck"),
  ]
)
