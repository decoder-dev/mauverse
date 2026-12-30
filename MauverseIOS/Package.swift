// swift-tools-version: 5.9
import PackageDescription

// The app is still generated with XcodeGen. This testable slice uses Foundation
// and Observation only, so schedule regressions can run on Linux and macOS.
let package = Package(
    name: "MAUverseSchedule",
    platforms: [.macOS(.v14), .iOS("18.0")],
    targets: [
        .target(name: "MAUverseSchedule", path: "Sources/Core", exclude: [
            "APIClient.swift", "HTMLTextCleaning.swift", "KeychainStore.swift",
            "OfficialNewsService.swift", "PhoneNumberFormatting.swift", "SessionStore.swift",
            "UniversityPortalCatalog.swift"
        ]),
        .testTarget(name: "ScheduleTests", dependencies: ["MAUverseSchedule"], path: "Tests")
    ]
)
