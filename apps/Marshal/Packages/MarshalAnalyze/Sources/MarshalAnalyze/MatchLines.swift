import Foundation
import MarshalRecords

public struct LineMatchProposal: Sendable, Equatable, Identifiable {
  public var id: String { billLineId }
  public var billLineId: String
  public var eobLineId: String
  public var confidence: Confidence
  public var reason: String

  public init(billLineId: String, eobLineId: String, confidence: Confidence, reason: String) {
    self.billLineId = billLineId
    self.eobLineId = eobLineId
    self.confidence = confidence
    self.reason = reason
  }
}

public func lineMatchAssertionKey(billLineId: String) -> String {
  "lineMatch:\(billLineId)"
}

public func recordedEobMatch(billLineId: String, assertions: [Assertion]) -> String? {
  latestAssertion(assertions, key: lineMatchAssertionKey(billLineId: billLineId))?.value.stringValue
    ?? latestAssertion(assertions, key: lineMatchAssertionKey(billLineId: billLineId))?.value.objectValue?["eobLineId"]?.stringValue
}

public func billLines(in view: CaseView) -> [ResolvedLine] {
  let eobIds = Set(view.documents.filter { $0.kind == .eob }.map(\.id))
  return view.lines.filter { !eobIds.contains($0.documentId) }
}

public func eobLines(in view: CaseView) -> [ResolvedLine] {
  let eobIds = Set(view.documents.filter { $0.kind == .eob }.map(\.id))
  return view.lines.filter { eobIds.contains($0.documentId) }
}

/// Propose bill→EOB matches from printed codes, dates, and amounts only.
/// Does not invent codes. High confidence requires the same code and date.
public func proposeLineMatches(_ view: CaseView) -> [LineMatchProposal] {
  let bills = billLines(in: view)
  let eobs = eobLines(in: view)
  guard !bills.isEmpty, !eobs.isEmpty else { return [] }

  var usedEob = Set<String>()
  var proposals: [LineMatchProposal] = []

  // Pass 1: exact code + date.
  for bill in bills.sorted(by: lineSort) {
    if recordedEobMatch(billLineId: bill.id, assertions: view.assertions) != nil { continue }
    guard let code = bill.code?.value, let date = bill.dateOfService else { continue }
    guard let eob = eobs.first(where: {
      !usedEob.contains($0.id)
        && $0.code?.value == code
        && $0.dateOfService == date
    }) else { continue }
    usedEob.insert(eob.id)
    proposals.append(
      LineMatchProposal(
        billLineId: bill.id,
        eobLineId: eob.id,
        confidence: .high,
        reason: "Same code and date on the bill and the explanation of benefits."
      )
    )
  }

  // Pass 2: same code, closest amount.
  for bill in bills.sorted(by: lineSort) {
    if proposals.contains(where: { $0.billLineId == bill.id }) { continue }
    if recordedEobMatch(billLineId: bill.id, assertions: view.assertions) != nil { continue }
    guard let code = bill.code?.value else { continue }
    let candidates = eobs.filter { !usedEob.contains($0.id) && $0.code?.value == code }
    guard let eob = bestAmountMatch(bill: bill, among: candidates) else { continue }
    usedEob.insert(eob.id)
    let conf: Confidence = bill.dateOfService == nil || eob.dateOfService == nil || bill.dateOfService == eob.dateOfService
      ? .medium
      : .low
    proposals.append(
      LineMatchProposal(
        billLineId: bill.id,
        eobLineId: eob.id,
        confidence: conf,
        reason: conf == .medium
          ? "Same code. Dates were missing or matched. Check the amounts on both pages."
          : "Same code, but the dates differ. Check the pages before you rely on this pair."
      )
    )
  }

  return proposals
}

public struct EobMatchAnalyzer: Analyzer {
  public let id = "eob-line-match"
  public let version = "1"
  public init() {}

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    let view = CaseView(
      caseId: input.caseId,
      episode: input.episode,
      profile: input.profile,
      documents: input.documents,
      pages: input.pages,
      lines: input.lines,
      extractions: input.extractions,
      assertions: input.assertions,
      runs: input.runs,
      actions: input.actions,
      jobs: input.jobs,
      disclosures: input.disclosures,
      status: input.status
    )
    let bills = billLines(in: view)
    let eobs = eobLines(in: view)
    guard !eobs.isEmpty, !bills.isEmpty else { return AnalyzerOutput() }

    var findings: [Finding] = []
    var unmatched: [ResolvedLine] = []
    var amountGaps: [(ResolvedLine, ResolvedLine)] = []

    for bill in bills {
      guard let eobId = recordedEobMatch(billLineId: bill.id, assertions: view.assertions),
            let eob = eobs.first(where: { $0.id == eobId })
      else {
        unmatched.append(bill)
        continue
      }
      if let billAmount = bill.billedCents {
        let eobAmount = eob.billedCents ?? eob.allowedCents
        if let eobAmount, abs(billAmount - eobAmount) >= 100 {
          amountGaps.append((bill, eob))
        }
      }
    }

    if !unmatched.isEmpty {
      findings.append(
        Finding(
          id: "unmatched-eob-lines",
          severity: .review,
          category: "eob_match",
          lineIds: unmatched.map(\.id),
          title: "Some bill lines are not matched to the explanation of benefits.",
          explanation:
            "An explanation of benefits is on this case, but these bill lines are not paired with it yet. Match them before you treat the plan’s numbers as the same charge.",
          confidence: .medium,
          confidenceReason: "No lineMatch assertion exists for these bill lines.",
          evidence: unmatched.map {
            Evidence(label: "Bill line \($0.lineNumber)", value: $0.code?.value ?? $0.descriptionFromBill ?? "Unclear line")
          },
          supportsActions: [],
          sources: []
        )
      )
    }

    for (bill, eob) in amountGaps {
      let billText = bill.billedCents.map(formatCents) ?? "—"
      let eobText = (eob.billedCents ?? eob.allowedCents).map(formatCents) ?? "—"
      findings.append(
        Finding(
          id: "eob-amount-gap-\(bill.id)",
          severity: .review,
          category: "eob_match",
          lineIds: [bill.id, eob.id],
          title: "The bill and the explanation of benefits show different amounts for this code.",
          explanation:
            "The bill lists \(billText). The explanation of benefits lists \(eobText). Ask which number applies to what you owe. A plan allowed amount is not always the same as the hospital’s charge.",
          confidence: .medium,
          confidenceReason: "The lines were matched, and the printed amounts differ by at least one dollar.",
          evidence: [
            Evidence(label: "Bill line \(bill.lineNumber)", value: billText),
            Evidence(label: "EOB line \(eob.lineNumber)", value: eobText),
          ],
          supportsActions: [.disputeProviderBill],
          sources: []
        )
      )
    }

    return AnalyzerOutput(findings: findings)
  }
}

private func lineSort(_ left: ResolvedLine, _ right: ResolvedLine) -> Bool {
  if left.lineNumber == right.lineNumber { return left.id < right.id }
  return left.lineNumber < right.lineNumber
}

private func bestAmountMatch(bill: ResolvedLine, among candidates: [ResolvedLine]) -> ResolvedLine? {
  guard let billAmount = bill.billedCents else { return candidates.first }
  return candidates.min { left, right in
    let leftDelta = abs((left.billedCents ?? left.allowedCents ?? Int.max) - billAmount)
    let rightDelta = abs((right.billedCents ?? right.allowedCents ?? Int.max) - billAmount)
    if leftDelta == rightDelta { return left.lineNumber < right.lineNumber }
    return leftDelta < rightDelta
  }
}

private extension JSONValue {
  var objectValue: [String: JSONValue]? {
    if case .object(let object) = self { return object }
    return nil
  }
}
