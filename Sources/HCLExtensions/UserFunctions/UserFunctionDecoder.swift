import Cty
import HCL
import Synchronization

enum UserFunctionDecoder {
  private static let functionBodySchema = HCLBodySchema(
    attributes: [
      HCLAttributeSchema(name: "params", isRequired: true),
      HCLAttributeSchema(name: "variadic_param", isRequired: false),
      HCLAttributeSchema(name: "result", isRequired: true),
    ])

  static func decode(
    _ body: any HCLBody, blockType: String,
    context contextFunction: @escaping @Sendable () -> HCLEvaluationContext?
  ) -> HCLResult<HCLPartial<[String: CtyFunction]>> {
    let schema = HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: blockType, labelNames: ["name"])]
    )
    var (partial, diagnostics) = body.partialContent(matching: schema).pair
    let content = partial.content
    let remain = partial.remainder
    if diagnostics.hasErrors {
      return HCLResult(HCLPartial(content: [:], remainder: remain), diagnostics: diagnostics)
    }

    // All of the functions of a body share one base context: the first
    // one that the context function gives.
    let baseContext = BaseContext(contextFunction)

    var functions: [String: CtyFunction] = [:]
    blocks: for block in content.blocks {
      let name = block.labels[0]
      let (functionContent, functionDiagnostics) = block.body.content(matching: functionBodySchema)
        .pair
      diagnostics.append(contentsOf: functionDiagnostics)
      if functionDiagnostics.hasErrors {
        continue
      }

      let paramsExpression = functionContent.attributes["params"]!.expression
      let resultExpression = functionContent.attributes["result"]!.expression
      let variadicParamExpression = functionContent.attributes["variadic_param"]?.expression

      let paramExpressions: [any HCLExpression]
      do {
        paramExpressions = try paramsExpression.requireStaticElements()
      } catch {
        diagnostics.append(contentsOf: error)
        continue
      }
      var params: [String] = []
      for paramExpression in paramExpressions {
        guard let param = paramExpression.staticKeyword else {
          diagnostics.append(
            .error(
              "Invalid param element",
              detail: "Each parameter name must be an identifier.",
              subject: paramExpression.range))
          continue blocks
        }
        params.append(param)
      }

      var variadicParam: String?
      if let variadicParamExpression {
        guard let keyword = variadicParamExpression.staticKeyword else {
          diagnostics.append(
            .error(
              "Invalid variadic_param",
              detail: "The variadic parameter name must be an identifier.",
              subject: variadicParamExpression.range))
          continue
        }
        variadicParam = keyword
      }

      let call: @Sendable ([CtyValue]) throws -> CtyValue = {
        [params, variadicParam] arguments in
        var variables: [String: CtyValue] = [:]
        // The cty function call ensures that there are at least as many
        // arguments as parameters.
        for (index, param) in params.enumerated() {
          variables[param] = arguments[index]
        }
        if let variadicParam {
          variables[variadicParam] = .tuple(Array(arguments[params.count...]))
        }
        let context = HCLEvaluationContext.child(of: baseContext.get(), variables: variables)

        let (result, resultDiagnostics) = resultExpression.evaluate(in: context).pair
        if resultDiagnostics.hasErrors {
          // The diagnostics are the error, so a caller can cast the error
          // to get them back.
          throw resultDiagnostics
        }
        return result
      }

      functions[name] = CtyFunction(
        parameters: params.map { CtyFunction.Parameter(name: $0, type: .dynamic) },
        variadicParameter: variadicParam.map {
          CtyFunction.Parameter(name: $0, type: .dynamic)
        },
        returning: { arguments in try call(arguments).type },
        implementation: { arguments, _ in try call(arguments) })
    }

    return HCLResult(
      HCLPartial(content: functions, remainder: remain), diagnostics: diagnostics)
  }
}

/// The base context of a set of user functions: the first non-`nil` result
/// of the context function. A lock guards the cached value, so a function
/// can be called from any thread.
private final class BaseContext: Sendable {
  private let function: @Sendable () -> HCLEvaluationContext?
  private let cached = Mutex<HCLEvaluationContext?>(nil)

  init(_ function: @escaping @Sendable () -> HCLEvaluationContext?) {
    self.function = function
  }

  func get() -> HCLEvaluationContext? {
    if let context = cached.withLock({ $0 }) {
      return context
    }
    guard let context = function() else { return nil }
    return cached.withLock { cached in
      if cached == nil {
        cached = context
      }
      return cached
    }
  }
}
