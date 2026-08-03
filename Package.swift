// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "BlackjackCore",
  platforms: [.macOS(.v13)],
  products: [
    .library(name: "BlackjackCore", targets: ["BlackjackCore"]),
    .executable(name: "BlackjackCoreChecks", targets: ["BlackjackCoreChecks"]),
  ],
  targets: [
    .target(
      name: "BlackjackCore",
      path: "BlackjackDisplayCoach/Core"
    ),
    .executableTarget(
      name: "BlackjackCoreChecks",
      dependencies: ["BlackjackCore"],
      path: "Tests/BlackjackCoreChecks"
    ),
  ]
)
