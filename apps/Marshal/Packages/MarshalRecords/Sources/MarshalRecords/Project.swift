public func resolveLines(
  extractions: [ExtractionRecord],
  corrections: [Correction]
) -> [ResolvedLine] {
  var latestByDocument: [String: ExtractionRecord] = [:]
  for extraction in extractions {
    if let current = latestByDocument[extraction.documentId] {
      if extraction.createdAt >= current.createdAt {
        latestByDocument[extraction.documentId] = extraction
      }
    } else {
      latestByDocument[extraction.documentId] = extraction
    }
  }

  var lines: [String: ResolvedLine] = [:]
  for extraction in latestByDocument.values {
    for line in extraction.lines {
      lines[line.id] = ResolvedLine(from: line)
    }
  }

  let ordered = corrections.sorted {
    if $0.at == $1.at { return $0.id < $1.id }
    return $0.at < $1.at
  }
  for correction in ordered {
    guard var line = lines[correction.lineId] else { continue }
    applyCorrection(&line, correction)
    line.correctedFields.append(correction.field)
    lines[correction.lineId] = line
  }

  return lines.values.sorted {
    if $0.lineNumber == $1.lineNumber { return $0.id < $1.id }
    return $0.lineNumber < $1.lineNumber
  }
}

public func deriveStatus(
  documents: [DocumentRecord],
  extractions: [ExtractionRecord],
  runCount: Int
) -> CaseStatus {
  if documents.isEmpty { return .empty }
  if extractions.isEmpty { return .needsExtraction }
  let hasItemized = documents.contains { $0.kind == .itemizedBill || $0.kind == .eob }
  let summaryOnly = documents.contains { $0.kind == .summaryBill } && !hasItemized
  if summaryOnly { return .needsItemizedBill }
  if runCount == 0 { return .readyToAnalyze }
  return .analyzed
}

public func latestAssertion(_ assertions: [Assertion], key: String) -> Assertion? {
  assertions
    .filter { $0.key == key }
    .sorted { $0.at < $1.at }
    .last
}

private func applyCorrection(_ line: inout ResolvedLine, _ correction: Correction) {
  switch correction.field {
  case .dateOfService:
    if let value = correction.value.stringValue { line.dateOfService = value }
  case .descriptionFromBill:
    if let value = correction.value.stringValue { line.descriptionFromBill = value }
  case .units:
    if let value = correction.value.intValue { line.units = Double(value) }
    else if case .number(let number) = correction.value { line.units = number }
  case .billedCents:
    if let value = correction.value.intValue { line.billedCents = value }
  case .allowedCents:
    if let value = correction.value.intValue { line.allowedCents = value }
  case .insurancePaidCents:
    if let value = correction.value.intValue { line.insurancePaidCents = value }
  case .patientResponsibilityCents:
    if let value = correction.value.intValue { line.patientResponsibilityCents = value }
  case .confidence:
    if let raw = correction.value.stringValue, let confidence = Confidence(rawValue: raw) {
      line.confidence = confidence
    }
  case .code:
    if case .object(let object) = correction.value,
       let systemRaw = object["system"]?.stringValue,
       let system = CodeSystem(rawValue: systemRaw),
       let value = object["value"]?.stringValue
    {
      let modifiers: [String]
      if case .array(let items) = object["modifiers"] {
        modifiers = items.compactMap(\.stringValue)
      } else {
        modifiers = []
      }
      line.code = CodeRef(system: system, value: value, modifiers: modifiers)
    }
  }
}
