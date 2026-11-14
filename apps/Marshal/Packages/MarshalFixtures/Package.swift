// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "MarshalFixtures",
  platforms: [
    .iOS(.v17),
    .macOS(.v14),
  ],
  products: [
    .library(name: "MarshalFixtures", targets: ["MarshalFixtures"]),
  ],
  dependencies: [
    .package(path: "../MarshalRecords"),
    .package(path: "../MarshalAnalyze"),
  ],
  targets: [
    .target(
      name: "MarshalFixtures",
      dependencies: ["MarshalRecords", "MarshalAnalyze"]
    ),
  ]
)
