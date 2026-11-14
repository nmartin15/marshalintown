public func fieldConfidence(
  _ line: ResolvedLine,
  _ field: ReadField
) -> Confidence {
  line.reads?.first(where: { $0.field == field })?.confidence ?? line.confidence
}
