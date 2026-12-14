// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "AlarmDomain", products: [.library(name: "AlarmDomain", targets: ["AlarmDomain"])], targets: [
    .target(name: "AlarmDomain", path: "Domain"),
    .testTarget(name: "AlarmDomainTests", dependencies: ["AlarmDomain"], path: "Tests")
])
