import Foundation
import SwiftLoggableMacro
import XCTest

// Expansion tests only compare source text. These tests compile and run the expanded code.

private enum Recorder {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var storage: [String] = []

    static func log(_ message: String) {
        lock.withLock { storage.append(message) }
    }

    /// Returns the recorded messages and clears them.
    static func drain() -> [String] {
        lock.withLock {
            defer { storage = [] }
            return storage
        }
    }
}

private enum SampleError: Error {
    case negative
}

@loggable(logger: Recorder.log)
private func add(_ a: Int, to b: Int) -> Int {
    let sum = a + b
    if sum > 100 { return 100 }
    return sum
}

@loggable(logger: { Recorder.log("LOG: \($0)") })
private func closureLogged(result: Int) -> Double {
    return 1
}

@loggable(logger: Recorder.log)
private func checked(_ value: Int) throws(SampleError) -> Int {
    if value < 0 { throw .negative }
    return value
}

@loggable(logger: Recorder.log)
private func delayed(_ value: Int) async throws -> Int {
    await Task.yield()
    return try checkedQuietly(value)
}

private func checkedQuietly(_ value: Int) throws -> Int {
    if value < 0 { throw SampleError.negative }
    return value
}

@loggable(logger: Recorder.log)
private func apply(_ body: () throws -> Int) rethrows -> Int {
    try body()
}

@loggable(logger: Recorder.log)
private func increment(_ value: inout Int) -> Int {
    value += 1
    return value
}

@loggable(logger: Recorder.log)
private func find(_ key: String?) -> String? {
    guard let key else { return nil }
    return key.uppercased()
}

@loggable(logger: Recorder.log)
private func opaque<T: Equatable>(_ value: T) -> some Equatable {
    return value
}

@loggable(logger: Recorder.log)
private func tuple(_ value: (
    Int,
    String
)) {
    _ = value
}

@loggable(logger: Recorder.log)
private func empty() {
}

private actor Counter {
    var count = 0

    @loggable(logger: Recorder.log)
    func next() async -> Int {
        count += 1
        await Task.yield()
        return count
    }
}

final class LoggableRuntimeTests: XCTestCase {

    override func setUp() {
        _ = Recorder.drain()
    }

    func testLogsInternalNamesAndEarlyReturn() {
        XCTAssertEqual(add(99, to: 5), 100)
        XCTAssertEqual(Recorder.drain(), [
            "Entering function: add",
            "Parameter 1 Name: a = 99 : of type : Int",
            "Parameter 2 Name: b = 5 : of type : Int",
            "Return value: 100",
            "Exiting function: add",
        ])
    }

    func testClosureLoggerAndParameterNamedResult() {
        XCTAssertEqual(closureLogged(result: 2), 1.0)
        XCTAssertEqual(Recorder.drain(), [
            "LOG: Entering function: closureLogged",
            "LOG: Parameter 1 Name: result = 2 : of type : Int",
            "LOG: Return value: 1.0",
            "LOG: Exiting function: closureLogged",
        ])
    }

    func testThrowingFunctionLogsExitWithoutReturnValue() {
        XCTAssertThrowsError(try checked(-1))
        XCTAssertEqual(Recorder.drain(), [
            "Entering function: checked",
            "Parameter 1 Name: value = -1 : of type : Int",
            "Exiting function: checked",
        ])
    }

    func testAsyncThrowingFunction() async throws {
        let value = try await delayed(3)
        XCTAssertEqual(value, 3)
        XCTAssertEqual(Recorder.drain().suffix(2), ["Return value: 3", "Exiting function: delayed"])
    }

    func testRethrowingFunction() {
        XCTAssertEqual(apply { 4 }, 4)
        XCTAssertEqual(Recorder.drain(), [
            "Entering function: apply",
            "Parameter 1 Name: body = (Function) : of type : () throws -> Int",
            "Return value: 4",
            "Exiting function: apply",
        ])
    }

    func testInoutParameterIsMutated() {
        var value = 1
        XCTAssertEqual(increment(&value), 2)
        XCTAssertEqual(value, 2)
    }

    func testOptionals() {
        XCTAssertNil(find(nil))
        XCTAssertEqual(Recorder.drain(), [
            "Entering function: find",
            "Parameter 1 Name: key = nil : of type : String?",
            "Return value: nil",
            "Exiting function: find",
        ])
    }

    func testOpaqueReturnType() {
        _ = opaque("x")
        XCTAssertEqual(Recorder.drain().suffix(2), ["Return value: x", "Exiting function: opaque"])
    }

    func testMultilineParameterType() {
        tuple((1, "a"))
        XCTAssertTrue(
            Recorder.drain().contains("Parameter 1 Name: value = (1, \"a\") : of type : ( Int, String )")
        )
    }

    func testEmptyBody() {
        empty()
        XCTAssertEqual(Recorder.drain(), ["Entering function: empty", "Exiting function: empty"])
    }

    func testActorMethod() async {
        let counter = Counter()
        let value = await counter.next()
        XCTAssertEqual(value, 1)
        XCTAssertEqual(Recorder.drain().suffix(2), ["Return value: 1", "Exiting function: next"])
    }
}
