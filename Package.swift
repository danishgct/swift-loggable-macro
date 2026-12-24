// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "SwiftLoggableMacro",
    platforms: [.macOS(.v12), .iOS(.v15), .tvOS(.v15), .watchOS(.v9), .macCatalyst(.v15)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "SwiftLoggableMacro",
            targets: ["SwiftLoggableMacro"]
        ),
        .executable(
            name: "SwiftLoggableMacroClient",
            targets: ["SwiftLoggableMacroClient"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "604.0.0"),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        // Macro implementation that performs the source transformation of a macro.
        .macro(
            name: "SwiftLoggableMacroMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax")
            ]
        ),

        // Library that exposes a macro as part of its API, which is used in client programs.
        .target(name: "SwiftLoggableMacro", dependencies: ["SwiftLoggableMacroMacros"]),

        // A client of the library, which is able to use the macro in its own code.
        .executableTarget(name: "SwiftLoggableMacroClient", dependencies: ["SwiftLoggableMacro"]),

        // Checks both the generated source and the behavior of the compiled expansion.
        .testTarget(
            name: "SwiftLoggableMacroTests",
            dependencies: [
                "SwiftLoggableMacro",
                "SwiftLoggableMacroMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax")
            ]
        ),
    ]
)
