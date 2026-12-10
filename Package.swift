// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "WorkflowVentas", platforms: [.macOS(.v14)], products: [
    .executable(name: "WorkflowVentas", targets: ["WorkflowVentas"]),
    .library(name: "WorkflowCore", targets: ["WorkflowCore"]),
    .executable(name: "WorkflowBrowserHost", targets: ["WorkflowBrowserHost"])
], targets: [ .target(name: "WorkflowCore"), .executableTarget(name: "WorkflowVentas", dependencies: ["WorkflowCore"]), .executableTarget(name: "WorkflowBrowserHost", dependencies: ["WorkflowCore"]), .testTarget(name: "WorkflowCoreTests", dependencies: ["WorkflowCore"]) ])
