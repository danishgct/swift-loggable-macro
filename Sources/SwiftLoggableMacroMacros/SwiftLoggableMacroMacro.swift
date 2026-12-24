import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// Errors thrown by ``LoggableMacro`` for invalid usage.
public enum LoggableMacroError: Error, CustomStringConvertible {
    case notAFunction

    public var description: String {
        switch self {
        case .notAFunction:
            return "@loggable can only be applied to functions"
        }
    }
}

/// A body macro that adds entry, exit, parameter and return value logging to functions and methods.
///
/// ```swift
/// @loggable
/// func foo(bar: Int) { ... }
///
/// @loggable(logger: { message in print("[CUSTOM]", message) })
/// func bar(baz: String) { ... }
/// ```
public struct LoggableMacro: BodyMacro {

    /// Expands the macro by injecting logging statements around the original body.
    /// - Parameters:
    ///   - node: The attribute syntax node containing macro arguments.
    ///   - declaration: The function declaration being modified.
    ///   - context: The macro expansion context.
    /// - Returns: The statements that make up the new function body.
    public static func expansion(
        of node: AttributeSyntax,
        providingBodyFor declaration: some DeclSyntaxProtocol & WithOptionalCodeBlockSyntax,
        in context: some MacroExpansionContext
    ) throws -> [CodeBlockItemSyntax] {
        guard let funcDecl = declaration.as(FunctionDeclSyntax.self) else {
            throw LoggableMacroError.notAFunction
        }
        guard let originalBody = funcDecl.body else {
            return []
        }

        let functionName = funcDecl.name.text
        let (logger, loggerBinding) = resolveLogger(from: node, in: context)

        var newBody: [CodeBlockItemSyntax] = []
        if let loggerBinding {
            newBody.append(loggerBinding)
        }
        newBody.append("\(logger)(\"Entering function: \(raw: functionName)\")")
        newBody += parameterLogs(for: funcDecl, logger: logger)

        let exitLog: CodeBlockItemSyntax = "\(logger)(\"Exiting function: \(raw: functionName)\")"
        let statements = originalBody.statements
        guard !statements.isEmpty else {
            // A trailing `defer` would trigger a compiler warning.
            newBody.append(exitLog)
            return newBody
        }
        newBody.append(
            """
            defer {
                \(exitLog)
            }
            """
        )

        guard let returnType = loggableReturnType(of: funcDecl) else {
            newBody += Array(statements)
            return newBody
        }

        // Run the original body in a closure so its result can be captured. The closure repeats the
        // function's effects and return type so the body type-checks as it did originally.
        let result = context.makeUniqueName("result")
        let effects = funcDecl.signature.effectSpecifiers
        let isAsync = effects?.asyncSpecifier != nil
        let throwsClause = effects?.throwsClause
        let callPrefix = (throwsClause != nil ? "try " : "") + (isAsync ? "await " : "")
        // `rethrows` is not allowed on closures.
        let isRethrowing = throwsClause?.throwsSpecifier.tokenKind == .keyword(.rethrows)
        let throwsText = isRethrowing ? " throws" : throwsClause.map { " \($0.trimmedDescription)" } ?? ""
        let signature = "()"
            + (isAsync ? " async" : "")
            + throwsText
            + closureReturnClause(for: returnType)

        newBody.append(
            """
            let \(result) = \(raw: callPrefix){ \(raw: signature) in
                \(statements.trimmed)
            }()
            """
        )
        let value = isOptional(returnType) ? "String(describing: \(result.text))" : result.text
        newBody.append("\(logger)(\"Return value: \\(\(raw: value))\")")
        newBody.append("return \(result)")
        return newBody
    }

    // MARK: - Logger

    /// Determines the expression used to call the logger.
    ///
    /// Function references such as `MyLogger.log` are called directly. Anything else (typically a closure)
    /// is first bound to a local constant, which gives it a contextual type and makes it callable.
    private static func resolveLogger(
        from node: AttributeSyntax,
        in context: some MacroExpansionContext
    ) -> (logger: ExprSyntax, binding: CodeBlockItemSyntax?) {
        guard case let .argumentList(arguments) = node.arguments,
              let expression = arguments.first?.expression.trimmed,
              !expression.is(NilLiteralExprSyntax.self) else {
            return ("print", nil)
        }
        if expression.is(DeclReferenceExprSyntax.self) || expression.is(MemberAccessExprSyntax.self) {
            return (expression, nil)
        }
        let name = context.makeUniqueName("logger")
        return ("\(name)", "let \(name): (String) -> Void = \(expression)")
    }

    // MARK: - Parameters

    /// Creates one logging statement per function parameter.
    private static func parameterLogs(
        for funcDecl: FunctionDeclSyntax,
        logger: ExprSyntax
    ) -> [CodeBlockItemSyntax] {
        funcDecl.signature.parameterClause.parameters.enumerated().map { index, parameter in
            // The internal name is the one that is visible inside the body.
            let token = parameter.secondName ?? parameter.firstName
            let name = token.identifier?.name ?? token.text
            let type = singleLineLiteralText(parameter.type) + (parameter.ellipsis?.text ?? "")
            let value = valueText(for: parameter, reference: token.text)
            return "\(logger)(\"Parameter \(raw: index + 1) Name: \(raw: name) = \(raw: value) : of type : \(raw: type)\")"
        }
    }

    /// Returns the string literal content that renders the parameter's value.
    private static func valueText(for parameter: FunctionParameterSyntax, reference: String) -> String {
        if reference == "_" {
            return "<unnamed>"
        }
        if parameter.type.is(PackExpansionTypeSyntax.self) {
            return "\\((repeat each \(reference)))"
        }

        var type = parameter.type
        if let attributed = type.as(AttributedTypeSyntax.self) {
            // These can't be copied implicitly, which string interpolation would require.
            for case let .simpleTypeSpecifier(specifier) in attributed.specifiers {
                switch specifier.specifier.tokenKind {
                case .keyword(.borrowing), .keyword(.consuming):
                    return "<\(specifier.specifier.text)>"
                default:
                    break
                }
            }
            type = attributed.baseType
        }
        if type.is(FunctionTypeSyntax.self) {
            // Non-escaping closures can't be interpolated; this is what Swift prints for the others.
            return "(Function)"
        }
        return isOptional(type) ? "\\(String(describing: \(reference)))" : "\\(\(reference))"
    }

    // MARK: - Return type

    /// Returns the function's return type, or `nil` if there is no return value that can be logged.
    private static func loggableReturnType(of funcDecl: FunctionDeclSyntax) -> TypeSyntax? {
        guard let type = funcDecl.signature.returnClause?.type.trimmed else {
            return nil
        }
        if ["Void", "Swift.Void", "()", "Never", "Swift.Never"].contains(type.description) {
            return nil
        }
        return type
    }

    /// Returns the closure's return clause, or an empty string if the type has to be inferred.
    private static func closureReturnClause(for type: TypeSyntax) -> String {
        // Opaque types can't be spelled in a closure signature.
        if type.tokens(viewMode: .sourceAccurate).contains(where: { $0.tokenKind == .keyword(.some) }) {
            return ""
        }
        if let unwrapped = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return " -> \(unwrapped.wrappedType.trimmedDescription)?"
        }
        return " -> \(type.trimmedDescription)"
    }

    // MARK: - Helpers

    /// Whether the type is spelled as an optional. Interpolating an optional directly causes a warning.
    private static func isOptional(_ type: TypeSyntax) -> Bool {
        type.is(OptionalTypeSyntax.self)
            || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
            || type.as(IdentifierTypeSyntax.self)?.name.text == "Optional"
    }

    /// Renders a type so that it can be embedded in a single-line string literal.
    private static func singleLineLiteralText(_ type: TypeSyntax) -> String {
        type.trimmedDescription
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .map { $0 == "\\" || $0 == "\"" ? "\\\($0)" : String($0) }
            .joined()
    }
}

@main
struct SwiftLoggableMacroPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        LoggableMacro.self,
    ]
}
