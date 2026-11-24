import HCL

/// A body with no content that gives the same error diagnostics from each of
/// its content methods.
///
/// A function that makes a body, and that cannot complete because of an
/// error, can return it. The error comes when a caller gets the content.
public struct HCLInvalidBody: HCLBody {
  private let diagnostics: HCLDiagnostics

  public let missingItemRange: HCLRange

  /// A body that gives the diagnostics.
  ///
  /// - Precondition: The diagnostics have at least one error.
  public init(_ diagnostics: HCLDiagnostics, missingItemRange: HCLRange = .unknown) {
    precondition(diagnostics.hasErrors, "the diagnostics of an invalid body have no error")
    self.diagnostics = diagnostics
    self.missingItemRange = missingItemRange
  }

  public func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    HCLResult(HCLBodyContent(missingItemRange: missingItemRange), diagnostics: diagnostics)
  }

  /// No content. The remaining body is this body, so it also gives the errors.
  public func partialContent(
    matching schema: HCLBodySchema
  ) -> HCLResult<HCLPartial<HCLBodyContent>> {
    content(matching: schema).map { HCLPartial(content: $0, remainder: self) }
  }

  public func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    HCLResult([:], diagnostics: diagnostics)
  }
}

extension HCLBody {
  /// A body with the content of this body, where each content method gives the
  /// diagnostics before its own.
  ///
  /// If the diagnostics have errors, the result has no content, as
  /// ``HCLInvalidBody`` does. If there are no diagnostics, the result is this
  /// body.
  ///
  /// A function that makes a body can use it to report errors and warnings, so
  /// that the caller sees them when it gets the content.
  public func reporting(_ diagnostics: HCLDiagnostics) -> any HCLBody {
    if diagnostics.isEmpty {
      return self
    }
    return ReportingBody(diagnostics: diagnostics, wrapped: self)
  }
}

private struct ReportingBody: HCLBody {
  let diagnostics: HCLDiagnostics
  let wrapped: any HCLBody

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    adding(to: HCLBodyContent(missingItemRange: missingItemRange)) {
      wrapped.content(matching: schema)
    }
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    let empty = HCLBodyContent(missingItemRange: missingItemRange)
    return adding(to: HCLPartial(content: empty, remainder: wrapped)) {
      wrapped.partialContent(matching: schema)
    }
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    adding(to: [:]) { wrapped.attributesOnly() }
  }

  var missingItemRange: HCLRange { wrapped.missingItemRange }

  /// The result of `read` after the diagnostics, or the empty value if they
  /// have errors.
  private func adding<Value>(
    to empty: Value, _ read: () -> HCLResult<Value>
  ) -> HCLResult<Value> {
    if diagnostics.hasErrors {
      return HCLResult(empty, diagnostics: diagnostics)
    }
    let result = read()
    return HCLResult(result.value, diagnostics: diagnostics + result.diagnostics)
  }
}
