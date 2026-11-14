// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "MarshalRecords",
  platforms: [
    .iOS(.v17),
    .macOS(.v14),
  ],
  products: [
    .library(name: "MarshalRecords", targets: ["MarshalRecords"]),
  ],
  targets: [
    .target(name: "MarshalRecords"),
    .testTarget(
      name: "MarshalRecordsTests",
      dependencies: ["MarshalRecords"]
    ),
  ]
)
