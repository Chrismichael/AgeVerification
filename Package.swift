// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AgeVerification",
    platforms: [.iOS(.v15), .macOS(.v12), .macCatalyst(.v15), .tvOS(.v15), .watchOS(.v8), .visionOS(.v1)],
    products: [.library(name: "AgeVerification", targets: ["AgeVerification"])],
    targets: [
        .target(name: "AgeVerification", resources: [.copy("PrivacyInfo.xcprivacy")]),
        .testTarget(name: "AgeVerificationTests", dependencies: ["AgeVerification"])
    ]
)
