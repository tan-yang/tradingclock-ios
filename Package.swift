// swift-tools-version: 5.9
import PackageDescription

// 业务逻辑包：只依赖 Foundation，不依赖 SwiftUI/UIKit。
// 因此可以直接在 Linux 上执行 `swift test`。
let package = Package(
    name: "TradingClockCore",
    platforms: [
        .iOS("26.0"),
        .macOS("14.0")
    ],
    products: [
        .library(name: "TradingClockCore", targets: ["TradingClockCore"])
    ],
    targets: [
        .target(name: "TradingClockCore"),
        .testTarget(name: "TradingClockCoreTests", dependencies: ["TradingClockCore"])
    ]
)
