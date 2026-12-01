// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OTPCatcher",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(name: "OTPExtractor", targets: ["OTPExtractor"]),
        .library(name: "OTPCatcherCore", targets: ["OTPCatcherCore"]),
        .executable(name: "otp-extract", targets: ["otp-extract"]),
    ],
    targets: [
        .target(
            name: "OTPExtractor",
            dependencies: []
        ),
        .target(
            name: "OTPCatcherCore",
            dependencies: ["OTPExtractor"]
        ),
        .executableTarget(
            name: "otp-extract",
            dependencies: ["OTPExtractor"]
        ),
        .testTarget(
            name: "OTPExtractorTests",
            dependencies: ["OTPExtractor", "OTPCatcherCore"]
        ),
    ]
)
