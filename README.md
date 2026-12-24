# swift-loggable-macro
A Swift macro that auto-injects function entry, exit, parameter, and return value logs at compile time using SwiftSyntax — perfect for debugging and observability.

---

## ✨ What It Does

The `@loggable` macro injects logging statements into your Swift functions. It works by:

- Logging when a function is entered and exited
- Logging all parameter names, values, and types
- Logging the return value, if there is one
- Supporting a custom logger (defaults to `print`)

---

## 🧪 Example

Annotate any function with `@loggable`:

```swift
@loggable
func greet(name: String) {
    print("Hello, \(name)!")
}
```

Will expand to:

```swift
print("Entering function: greet")
print("Parameter 1 Name: name = \(name) : of type : String")
defer {
    print("Exiting function: greet")
}
print("Hello, \(name)!")
```

You can also use a custom logger, either a function that takes a `String`:

```swift
@loggable(logger: MyLogger.log)
func calculate(a: Int, b: Int) -> Int {
    return a + b
}
```

or a closure:

```swift
@loggable(logger: { print("LOG: \($0)") })
func calculate(a: Int, b: Int) -> Int {
    return a + b
}
```

---

## 🔧 Installation

### Requirements

- Swift 6.4+
- macOS 12, iOS 15, tvOS 15, watchOS 9 or Mac Catalyst 15 and later, or Linux
- [swift-syntax](https://github.com/swiftlang/swift-syntax) 604 (resolved automatically)

---

## 🛠️ How It Works

The macro conforms to `BodyMacro` and rewrites function bodies at compile-time using SwiftSyntax. It performs:

1. Validation — Ensures macro is only applied to functions.
2. Parameter analysis — Builds string interpolations for each parameter.
3. Function body reconstruction — Injects entry/exit logs + original statements. If the function returns a value, the original statements run inside a closure so the result can be logged.

`async`, `throws`, typed throws, `rethrows`, generic, `inout` and opaque (`some`) signatures are supported.

You can view the macro logic inside `SwiftLoggableMacroMacro.swift`

### Limitations

- Only functions and methods are supported, not initializers or accessors.
- `borrowing` and `consuming` parameters, closures and unnamed (`_`) parameters are logged without their value.
- Noncopyable return values, and type aliases of non-escaping closure types, can't be logged and fail to compile.
- A function that returns a value can't `consume` one of its parameters, because its body runs inside a closure.
- Values are logged as they are. Don't annotate functions that handle passwords, tokens or personal data.

---

## 💡 Potential Extensions

- Measure execution time
- Integrate `os_log` / `Logger`
- Toggle logging by build config
- Add trace IDs or timestamps

---

## 🧑‍💻 Author

Created by [Danish Phiroz](https://medium.com/@danishphiroz)  
👉 Follow for more Swift & macro-based development tutorials.

---

## 📜 License

MIT License
