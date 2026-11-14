// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "MarshalAnalyze",
  platforms: [
    .iOS(.v17),
    .macOS(.v14),
  ],
  products: [
    .library(name: "MarshalAnalyze", targets: ["MarshalAnalyze"]),
  ],
  dependencies: [
    .package(path: "../MarshalRecords"),
  ],
  targets: [
    .target(
      name: "MarshalAnalyze",
      dependencies: ["MarshalRecords"]
    ),
    .testTarget(
      name: "MarshalAnalyzeTests",
      dependencies: ["MarshalAnalyze", "MarshalRecords"]
    ),
  ]
)
