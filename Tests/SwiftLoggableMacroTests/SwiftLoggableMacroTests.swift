import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest
import SwiftLoggableMacroMacros

let testMacros: [String: Macro.Type] = [
    "loggable": LoggableMacro.self,
]

final class SwiftLoggableMacroTests: XCTestCase {

    // Test case for a function with no return value
    func testMacroOnFunctionWithoutReturnValue() {
        assertMacroExpansion(
            """
            @loggable
            func greet(name: String) {
                print("Hello, \\(name)")
            }
            """,
            expandedSource: """
            func greet(name: String) {
                print("Entering function: greet")
                print("Parameter 1 Name: name = \\(name) : of type : String")
                defer {
                    print("Exiting function: greet")
                }
                print("Hello, \\(name)")
            }
            """,
            macros: testMacros
        )
    }

    // Test case for a function with a return value
    func testMacroOnFunctionWithReturnValue() {
        assertMacroExpansion(
            """
            @loggable
            func add(a: Int, b: Int) -> Int {
                return a + b
            }
            """,
            expandedSource: """
            func add(a: Int, b: Int) -> Int {
                print("Entering function: add")
                print("Parameter 1 Name: a = \\(a) : of type : Int")
                print("Parameter 2 Name: b = \\(b) : of type : Int")
                defer {
                    print("Exiting function: add")
                }
                let __macro_local_6resultfMu_ = { () -> Int in
                    return a + b
                }()
                print("Return value: \\(__macro_local_6resultfMu_)")
                return __macro_local_6resultfMu_
            }
            """,
            macros: testMacros
        )
    }

    // Test case for a function with a custom logger
    func testMacroWithCustomLogger() {
        assertMacroExpansion(
            """
            @loggable(logger: MyLogger.log)
            func subtract(a: Int, b: Int) -> Int {
                return a - b
            }
            """,
            expandedSource: """
            func subtract(a: Int, b: Int) -> Int {
                MyLogger.log("Entering function: subtract")
                MyLogger.log("Parameter 1 Name: a = \\(a) : of type : Int")
                MyLogger.log("Parameter 2 Name: b = \\(b) : of type : Int")
                defer {
                    MyLogger.log("Exiting function: subtract")
                }
                let __macro_local_6resultfMu_ = { () -> Int in
                    return a - b
                }()
                MyLogger.log("Return value: \\(__macro_local_6resultfMu_)")
                return __macro_local_6resultfMu_
            }
            """,
            macros: testMacros
        )
    }

    // Test case for a function with no parameters
    func testMacroOnFunctionWithNoParameters() {
        assertMacroExpansion(
            """
            @loggable
            func doSomething() -> String {
                return "Done"
            }
            """,
            expandedSource: """
            func doSomething() -> String {
                print("Entering function: doSomething")
                defer {
                    print("Exiting function: doSomething")
                }
                let __macro_local_6resultfMu_ = { () -> String in
                    return "Done"
                }()
                print("Return value: \\(__macro_local_6resultfMu_)")
                return __macro_local_6resultfMu_
            }
            """,
            macros: testMacros
        )
    }

    // Test case for a closure logger, which is bound to a local constant
    func testMacroWithClosureLogger() {
        assertMacroExpansion(
            """
            @loggable(logger: { print("LOG: \\($0)") })
            func run(for name: String?) {
                work()
            }
            """,
            expandedSource: """
            func run(for name: String?) {
                let __macro_local_6loggerfMu_: (String) -> Void = {
                    print("LOG: \\($0)")
                }
                __macro_local_6loggerfMu_("Entering function: run")
                __macro_local_6loggerfMu_("Parameter 1 Name: name = \\(String(describing: name)) : of type : String?")
                defer {
                    __macro_local_6loggerfMu_("Exiting function: run")
                }
                work()
            }
            """,
            macros: testMacros
        )
    }

    // Test case for the effects of the original function being repeated on the closure
    func testMacroOnAsyncThrowingFunction() {
        assertMacroExpansion(
            """
            @loggable
            func load() async throws(LoadError) -> Int {
                try await fetch()
            }
            """,
            expandedSource: """
            func load() async throws(LoadError) -> Int {
                print("Entering function: load")
                defer {
                    print("Exiting function: load")
                }
                let __macro_local_6resultfMu_ = try await { () async throws(LoadError) -> Int in
                    try await fetch()
                }()
                print("Return value: \\(__macro_local_6resultfMu_)")
                return __macro_local_6resultfMu_
            }
            """,
            macros: testMacros
        )
    }

    // Test case for a declaration that isn't a function
    func testMacroOnInitializerIsRejected() {
        assertMacroExpansion(
            """
            struct Value {
                @loggable
                init() {
                }
            }
            """,
            expandedSource: """
            struct Value {
                init() {
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@loggable can only be applied to functions", line: 2, column: 5)
            ],
            macros: testMacros
        )
    }
}
