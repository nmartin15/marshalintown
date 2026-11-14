import Foundation
import MarshalRecords

public func runAnalyzers(
  view: CaseView,
  analyzers: [any Analyzer],
  today: String
) -> AnalysisRunDraft {
  let input = AnalysisInput(view: view, now: String(today.prefix(10)))
  var draft = AnalysisRunDraft(
    summary: .init(billedCents: billedTotal(view), amountDueCents: amountDue(view), possibleErrorCents: 0)
  )

  for analyzer in analyzers {
    draft.analyzerVersions.append(AnalysisRun.AnalyzerVersion(id: analyzer.id, version: analyzer.version))
    let output = analyzer.run(input)
    draft.findings.append(contentsOf: output.findings ?? [])
    draft.benchmarks.append(contentsOf: output.benchmarks ?? [])
    draft.protections.append(contentsOf: output.protections ?? [])
    draft.deadlines.append(contentsOf: output.deadlines ?? [])
    if let blocked = output.blocked, !blocked.isEmpty {
      draft.blocked.append(AnalysisRun.BlockedAnalyzer(analyzerId: analyzer.id, missingFacts: blocked))
    }
  }

  draft.summary.possibleErrorCents = draft.findings.reduce(0) { $0 + ($1.possibleErrorCents ?? 0) }
  if let charity = draft.protections.first(where: { $0.id == "wa-charity-care" }) {
    draft.summary.charityCare = AnalysisRun.AnalysisSummary.CharityCareSummary(
      applies: charity.applies,
      minimumDiscountPercent: charity.minimumDiscountPercent,
      estimatedDiscountCents: charity.estimatedDiscountCents,
      reason: charity.explanation
    )
  }
  return draft
}

public func analyzeCase(
  library: Library,
  caseId: String,
  analyzers: [any Analyzer],
  today: String = ISO8601DateFormatter().string(from: Date())
) async throws -> AnalysisRun {
  let view = try await library.project(caseId: caseId)
  return try await library.saveRun(caseId: caseId, draft: runAnalyzers(view: view, analyzers: analyzers, today: today))
}

private func billedTotal(_ view: CaseView) -> Int? {
  if !view.lines.isEmpty, view.lines.allSatisfy({ $0.billedCents != nil }) {
    return view.lines.reduce(0) { $0 + ($1.billedCents ?? 0) }
  }
  let totals = view.extractions.compactMap(\.totals?.billedCents)
  guard !totals.isEmpty else { return nil }
  return totals.reduce(0, +)
}

private func amountDue(_ view: CaseView) -> Int? {
  for extraction in view.extractions {
    if let due = extraction.totals?.amountDueCents { return due }
    if let patient = extraction.totals?.patientResponsibilityCents { return patient }
  }
  return nil
}
