import Cty
import HCL

extension HCLBody {
  /// A body that expands the `dynamic` blocks of this body, which declare
  /// nested blocks from the elements of a collection.
  ///
  /// The context is used to evaluate the `for_each` and `labels` arguments of
  /// the dynamic blocks, so those expressions can use variables and functions
  /// besides the iterator variable of the iteration.
  ///
  /// There are no diagnostics here, because no block expands until a caller
  /// gets the content of the result. Then only the blocks that the schema
  /// selects expand.
  ///
  /// Dynamic blocks in nested blocks also expand, including dynamic blocks in
  /// other dynamic blocks, for iteration in more than one dimension. Only
  /// nesting can make the `dynamic` blocks themselves dynamic.
  ///
  /// ```hcl
  /// parent {
  ///   dynamic "child" {
  ///     for_each = child_objs
  ///     content {
  ///       dynamic "grandchild" {
  ///         for_each = child.value.children
  ///         labels   = [grandchild.key]
  ///         content {
  ///           parent_key = child.key
  ///           value      = grandchild.value
  ///         }
  ///       }
  ///     }
  ///   }
  /// }
  /// ```
  ///
  /// - Parameters:
  ///   - context: The context of the arguments of the dynamic blocks.
  ///   - check: A function that checks the value of each `for_each` argument.
  ///     Its arguments are the value, with its marks, the expression and the
  ///     context. A dynamic block does not expand if the function gives an
  ///     error.
  public func expandingDynamicBlocks(
    in context: HCLEvaluationContext? = nil,
    checkingForEach check: (
      @Sendable (CtyValue, any HCLExpression, HCLEvaluationContext?) -> HCLDiagnostics
    )? = nil
  ) -> any HCLBody {
    ExpandBody(original: self, forEachContext: context, checkForEach: check)
  }

  /// The variables that a decode of this body with the spec needs, where the
  /// body has `dynamic` blocks.
  ///
  /// Use it in place of `HCLSpec.variables(in:)` before
  /// ``HCL/HCLBody/expandingDynamicBlocks(in:checkingForEach:)``. The result
  /// has the variables of the `for_each` and `labels` arguments and of the
  /// `content` blocks, without the iterator variables.
  public func dynamicBlockVariables(
    for spec: HCLSpec, scope: HCLDynamicBlockVariableScope = .all
  ) -> [HCLTraversal] {
    collectVariables(of: self, scope: scope, start: spec) { spec, _ in
      (spec.impliedSchema, { blockType in spec.blockContentSpecs[blockType] })
    }
  }

  /// The variables that a read of this body needs, where the body has
  /// `dynamic` blocks, for a caller that has a schema for each block.
  ///
  /// - Parameters:
  ///   - scope: The variables to include.
  ///   - schema: A function that gives the schema of a body, or `nil` to
  ///     leave the body out. Its arguments are the types of the blocks around
  ///     the body, the outermost first, and the body. The list of types is
  ///     empty for this body.
  public func dynamicBlockVariables(
    scope: HCLDynamicBlockVariableScope = .all,
    schema: (_ blockTypes: [String], _ body: any HCLBody) -> HCLBodySchema?
  ) -> [HCLTraversal] {
    collectVariables(of: self, scope: scope, start: []) { (path: [String], body) in
      schema(path, body).map { ($0, { blockType in path + [blockType] }) }
    }
  }
}

/// The variables that a search of a body with `dynamic` blocks includes.
public enum HCLDynamicBlockVariableScope: Hashable, Sendable {
  /// All the variables that a read of the expanded body needs.
  case all

  /// Only the variables that the expansion of the dynamic blocks needs: those
  /// in their `for_each` and `labels` arguments.
  case expansionOnly
}
