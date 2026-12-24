// swift-tools-version: 6.0
import PackageDescription

// The build script retries with TOUCHDECK_SWIFT5=1 if a newer SDK's concurrency
// annotations reject code that was correct when it was written.
let mode: SwiftLanguageMode = Context.environment["TOUCHDECK_SWIFT5"] == nil ? .v6 : .v5

var products: [Product] = [.library(name: "TouchDeckCore", targets: ["TouchDeckCore"])]
var targets: [Target] = [
    // Zones, gestures, actions, profiles, storage. No Apple UI frameworks, so its
    // tests also run on Linux.
    .target(name: "TouchDeckCore", swiftSettings: [.swiftLanguageMode(mode)]),
    .testTarget(name: "TouchDeckCoreTests", dependencies: ["TouchDeckCore"], exclude: ["Fixtures"], swiftSettings: [.swiftLanguageMode(mode)]),
]

#if os(macOS)
products.append(.executable(name: "TouchDeck", targets: ["TouchDeck"]))
targets += [
    // The record layout MultitouchSupport hands us. A header only: nothing links
    // against the private framework.
    .target(name: "CMultitouch"),
    // Everything that talks to macOS: trackpad, pointer, displays, audio, media.
    .target(name: "TouchDeckSystem", dependencies: ["TouchDeckCore", "CMultitouch"], swiftSettings: [.swiftLanguageMode(mode)]),
    .executableTarget(name: "TouchDeck", dependencies: ["TouchDeckCore", "TouchDeckSystem"], swiftSettings: [.swiftLanguageMode(mode)]),
    .testTarget(name: "TouchDeckSystemTests", dependencies: ["TouchDeckCore", "TouchDeckSystem"], swiftSettings: [.swiftLanguageMode(mode)]),
]
#endif

let package = Package(
    name: "TouchDeck",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
