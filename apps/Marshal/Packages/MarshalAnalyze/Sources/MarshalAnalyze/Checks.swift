import MarshalRecords

private let distinguishing: Set<String> = ["26", "TC", "LT", "RT", "50", "59", "XE", "XS", "XP", "XU"]

public struct DuplicateAnalyzer: Analyzer {
  public let id = "duplicates"
  public let version = "1"
  public init() {}

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    var groups: [String: [ResolvedLine]] = [:]
    for line in input.lines {
      guard let code = line.code, let date = line.dateOfService else { continue }
      let key = [code.system.rawValue, code.value, date, modifierKey(line)].joined(separator: "|")
      groups[key, default: []].append(line)
    }
    var findings: [Finding] = []
    for group in groups.values where group.count >= 2 {
      let ordered = group.sorted { $0.lineNumber < $1.lineNumber }
      let extra = Array(ordered.dropFirst())
      let dollars: Int? = extra.allSatisfy({ $0.billedCents != nil })
        ? extra.reduce(0) { $0 + ($1.billedCents ?? 0) }
        : nil
      let unsure = ordered.contains {
        fieldConfidence($0, .code) == .low
          || fieldConfidence($0, .dateOfService) == .low
          || fieldConfidence($0, .billedCents) == .low
      }
      let code = ordered.first?.code?.value ?? "this code"
      findings.append(
        Finding(
          id: "duplicate-\(ordered.map(\.id).joined(separator: "-"))",
          severity: unsure ? .review : .likelyError,
          category: "duplicate",
          lineIds: ordered.map(\.id),
          title: "Code \(code) appears more than once on the same day.",
          explanation: unsure
            ? "The same code, date, and modifiers appear more than once, but one of those reads was uncertain. Check the page before treating this as a billing error."
            : "The same code, date, and modifiers were billed more than once. Ask the provider if one of these lines is a copy. A repeated charge can be a billing error.",
          confidence: unsure ? .low : .high,
          confidenceReason: unsure
            ? "One of these lines was hard to read, so the repeated charge is not counted as an error."
            : "The code, date, and distinguishing modifiers match.",
          evidence: ordered.map {
            Evidence(
              label: "Line \($0.lineNumber)",
              value: $0.billedCents.map { "\(code) for \(formatCents($0))" } ?? code
            )
          },
          possibleErrorCents: unsure ? nil : dollars,
          supportsActions: [.disputeProviderBill],
          sources: []
        )
      )
    }
    return AnalyzerOutput(findings: findings)
  }
}

public struct MathAnalyzer: Analyzer {
  public let id = "math"
  public let version = "1"
  public init() {}

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    var findings: [Finding] = []
    for extraction in input.extractions {
      guard let expected = extraction.totals?.billedCents else { continue }
      if extraction.header?.first(where: { $0.field == .totalBilled })?.confidence == .low { continue }
      let lines = input.lines.filter { $0.documentId == extraction.documentId }
      guard !lines.isEmpty, lines.allSatisfy({ $0.billedCents != nil }) else { continue }
      if lines.contains(where: { fieldConfidence($0, .billedCents) == .low }) { continue }
      let actual = lines.reduce(0) { $0 + ($1.billedCents ?? 0) }
      guard actual != expected else { continue }
      findings.append(
        Finding(
          id: "math-\(extraction.id)",
          severity: .likelyError,
          category: "math",
          lineIds: lines.map(\.id),
          title: "The line charges do not add up to the total.",
          explanation: "The lines add up to \(formatCents(actual)). The document total is \(formatCents(expected)). Ask the provider which number is right.",
          confidence: .high,
          confidenceReason: "Both numbers are printed on the document, and they differ.",
          evidence: [
            Evidence(label: "Lines", value: formatCents(actual)),
            Evidence(label: "Document total", value: formatCents(expected)),
          ],
          supportsActions: [.disputeProviderBill],
          sources: []
        )
      )
    }
    return AnalyzerOutput(findings: findings)
  }
}

public struct ItemizedBillAnalyzer: Analyzer {
  public let id = "itemized-bill"
  public let version = "1"
  public init() {}

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    var findings: [Finding] = []
    let hasItemized = input.documents.contains { $0.kind == .itemizedBill || $0.kind == .eob }
    let hasSummary = input.documents.contains { $0.kind == .summaryBill }
    if hasSummary && !hasItemized {
      findings.append(
        Finding(
          id: "needs-itemized-bill",
          severity: .review,
          category: "needs_itemized_bill",
          lineIds: [],
          title: "This is a summary bill.",
          explanation:
            "A summary bill does not show each code and charge. Ask for an itemized bill before you decide a charge is wrong. Prices cannot be compared until the codes are printed.",
          confidence: .high,
          confidenceReason: "The document was marked as a summary bill, and no itemized bill is in the case.",
          evidence: [],
          supportsActions: [.requestItemizedBill],
          sources: []
        )
      )
    }
    let missingCodes = input.lines.filter { $0.code == nil }
    if !missingCodes.isEmpty {
      findings.append(
        Finding(
          id: "missing-codes",
          severity: .review,
          category: "needs_itemized_bill",
          lineIds: missingCodes.map(\.id),
          title: "Some lines have no code.",
          explanation: "Marshal compares a price only when the code is printed on the bill. Ask the provider for the missing codes.",
          confidence: .high,
          confidenceReason: "Those lines have no procedure code.",
          evidence: missingCodes.map {
            Evidence(label: "Line \($0.lineNumber)", value: $0.descriptionFromBill ?? "No description")
          },
          supportsActions: [.requestItemizedBill],
          sources: []
        )
      )
    }
    return AnalyzerOutput(findings: findings)
  }
}

public struct ConfidenceAnalyzer: Analyzer {
  public let id = "extraction-confidence"
  public let version = "1"
  public init() {}

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    let low = input.lines.filter {
      $0.confidence == .low || ($0.reads?.contains(where: { $0.confidence == .low }) ?? false)
    }
    guard !low.isEmpty else { return AnalyzerOutput() }
    return AnalyzerOutput(
      findings: [
        Finding(
          id: "low-confidence-lines",
          severity: .review,
          category: "extraction_confidence",
          lineIds: low.map(\.id),
          title: "Check these lines against the page.",
          explanation: "The reading of these lines was uncertain. Compare them to the bill before you rely on them.",
          confidence: .low,
          confidenceReason: "The extractor marked the line as low confidence.",
          evidence: low.map {
            Evidence(label: "Line \($0.lineNumber)", value: $0.descriptionFromBill ?? $0.code?.value ?? "Unclear line")
          },
          supportsActions: [],
          sources: []
        ),
      ]
    )
  }
}

private func modifierKey(_ line: ResolvedLine) -> String {
  (line.code?.modifiers ?? [])
    .map { $0.uppercased() }
    .filter { distinguishing.contains($0) }
    .sorted()
    .joined(separator: ",")
}
