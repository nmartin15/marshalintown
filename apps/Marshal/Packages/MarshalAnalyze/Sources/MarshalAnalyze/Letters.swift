import Foundation
import MarshalRecords

public struct LetterDraft: Sendable {
  public var missingFacts: [String]
  public var body: String?

  public init(missingFacts: [String], body: String? = nil) {
    self.missingFacts = missingFacts
    self.body = body
  }
}

public func itemizedBillLetter(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  if view.episode.providerName == nil && view.episode.facilityName == nil {
    missingFacts.append("provider name")
  }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }
  let who = view.episode.providerName ?? view.episode.facilityName!
  let dates: String
  if let start = view.episode.serviceStart {
    if let end = view.episode.serviceEnd, end != start {
      dates = "\(start) to \(end)"
    } else {
      dates = start
    }
  } else {
    dates = "the dates on my bill"
  }
  let account = view.episode.accountRef ?? "the account number on the bill I received"
  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))

    Billing department
    \(who)

    Hello,

    Please send me an itemized bill for my care. Please list every charge on its own line. Each line should show the date, the procedure code, the units, and the charge.

    Account: \(account)
    Dates of service: \(dates)

    Please also send the explanation of benefits if you have it. I will write my name and address on this letter before I send it.

    Thank you.
    """
  )
}

public func charityCareLetter(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  if view.profile.state != "WA" { missingFacts.append("a Washington address") }
  if view.episode.facilityKind != .hospital { missingFacts.append("confirmation this is a hospital bill") }
  if view.episode.facilityName == nil && view.episode.providerName == nil {
    missingFacts.append("hospital name")
  }
  if view.profile.householdSize == nil { missingFacts.append("household size") }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }

  let hospital = view.episode.facilityName ?? view.episode.providerName!
  let dates = view.episode.serviceStart ?? "the date on my bill"
  let account = view.episode.accountRef.map { "Account: \($0)\n" } ?? ""
  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))

    Charity care office
    \(hospital)

    Hello,

    Please send me your charity care application and the income rules for my household. I was treated at your hospital on \(dates).
    \(account)There are \(view.profile.householdSize!) people in my household. I live in Washington.

    I will write my name and address on this letter before I send it.

    Thank you.
    """
  )
}

public func disputeProviderLetter(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  if view.episode.providerName == nil && view.episode.facilityName == nil {
    missingFacts.append("provider name")
  }
  let findings = disputeFindings(view)
  if findings.isEmpty { missingFacts.append("a charge these checks can ask about") }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }

  let who = view.episode.providerName ?? view.episode.facilityName!
  let asks = findings.enumerated().map { index, finding in
    "\(index + 1). \(askFor(finding, lines: linesFor(view, finding)))"
  }.joined(separator: "\n\n")

  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))

    Billing department
    \(who)

    Hello,

    Please review these items on my bill.
    \(accountBlock(view))
    \(asks)

    I will write my name and address on this letter before I send it.

    Thank you.
    """
  )
}

public func callCard(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  if view.episode.providerName == nil && view.episode.facilityName == nil {
    missingFacts.append("provider name")
  }
  let findings = disputeFindings(view)
  if findings.isEmpty { missingFacts.append("a charge these checks can ask about") }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }

  let who = view.episode.providerName ?? view.episode.facilityName!
  let asks = findings.enumerated().map { index, finding in
    "\(index + 1). \(callLine(finding, lines: linesFor(view, finding)))"
  }.joined(separator: "\n")

  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))
    \(who)
    \(accountBlock(view))
    Have the bill in front of you.

    \(asks)

    You decide what to say. This is not legal, medical, or financial advice.
    """
  )
}

public func gfeDisputeLetter(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  if view.episode.providerName == nil && view.episode.facilityName == nil {
    missingFacts.append("provider name")
  }
  let estimate = latestAssertion(view.assertions, key: "goodFaithEstimateCents")?.value.intValue
  if estimate == nil { missingFacts.append("the written good faith estimate amount") }
  let billed = billedTotal(view)
  if billed == nil { missingFacts.append("the total billed charges") }
  let protection = view.runs.last?.protections.first { $0.id == "gfe-dispute" }
  if protection?.applies != .yes && protection?.applies != .maybe {
    missingFacts.append("facts that meet the $400 good faith estimate gap")
  }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }

  let who = view.episode.providerName ?? view.episode.facilityName!
  let estimateText = formatCents(estimate!)
  let billedText = formatCents(billed!)
  let gap = formatCents(billed! - estimate!)
  let billDate = latestAssertion(view.assertions, key: "initialBillDate")?.value.stringValue
    ?? "the date on the first bill"
  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))

    Billing department
    \(who)

    Hello,

    I did not use insurance for this care. You gave me a written good faith estimate of \(estimateText). The bill is \(billedText), which is \(gap) more than that estimate.

    \(accountBlock(view))
    Date of the first bill: \(billDate)

    Please confirm whether you will start the federal patient-provider dispute process under 45 CFR 149.620, or send me the form to start it. I understand there is a $25 fee for that process.

    I will write my name and address on this letter before I send it. This is not legal advice.

    Thank you.
    """
  )
}

public func nsaInquiryLetter(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  if view.episode.providerName == nil && view.episode.facilityName == nil {
    missingFacts.append("provider name")
  }
  if view.profile.coverage == .unknown { missingFacts.append("coverage") }
  if view.episode.careSetting == nil { missingFacts.append("how the care was delivered") }
  let protection = view.runs.last?.protections.first { $0.id == "nsa-balance-billing" }
  if protection?.applies == .no {
    missingFacts.append("facts that could support surprise-bill protection")
  }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }

  let who = view.episode.providerName ?? view.episode.facilityName!
  let setting = view.episode.careSetting.map(careSettingWords) ?? "this visit"
  let network = view.episode.network.map(networkWords) ?? "network status not entered"
  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))

    Billing department
    \(who)

    Hello,

    Please review whether the No Surprises Act limits what I can be billed for this visit.

    \(accountBlock(view))
    Kind of visit: \(setting)
    Network: \(network)

    Please tell me in writing whether this charge is protected under the No Surprises Act, and what amount, if any, I still owe as my cost sharing.

    I will write my name and address on this letter before I send it. This is not a federal complaint and not legal advice.

    Thank you.
    """
  )
}

public func appealDenialLetter(view: CaseView, today: String) -> LetterDraft {
  var missingFacts: [String] = []
  let hasDenial = view.documents.contains { $0.kind == .denial }
  if !hasDenial { missingFacts.append("a denial letter on this case") }
  if view.episode.payerName == nil { missingFacts.append("the insurer or plan name") }
  let reason = latestAssertion(view.assertions, key: "denialReason")?.value.stringValue
  if reason == nil { missingFacts.append("the denial reason printed on the letter") }
  let deadline = latestAssertion(view.assertions, key: "appealDeadline")?.value.stringValue
  if deadline == nil { missingFacts.append("the appeal deadline") }
  if !missingFacts.isEmpty { return LetterDraft(missingFacts: missingFacts) }

  let payer = view.episode.payerName!
  return LetterDraft(
    missingFacts: missingFacts,
    body: """
    \(today.prefix(10))

    Appeals
    \(payer)

    Hello,

    Please treat this as an appeal of the denial on my claim.

    \(accountBlock(view))
    Denial reason on your letter: \(reason!)
    Appeal deadline on your letter: \(deadline!)

    Please send a written decision and the next review step if this appeal is denied. I will write my name and address on this letter before I send it. This is not legal advice.

    Thank you.
    """
  )
}

/// Next steps the phone can offer for this case, including actions whose letter is not ready yet.
public func nextSteps(for view: CaseView) -> [NextStep] {
  var steps: [NextStep] = []
  let kinds = Set(view.runs.last?.findings.flatMap(\.supportsActions) ?? [])
  let gfe = view.runs.last?.protections.first { $0.id == "gfe-dispute" }
  let nsa = view.runs.last?.protections.first { $0.id == "nsa-balance-billing" }
  let today = ISO8601DateFormatter().string(from: Date())

  if kinds.contains(.requestItemizedBill) || view.lines.isEmpty {
    let draft = itemizedBillLetter(view: view, today: today)
    steps.append(step(.requestItemizedBill, draft: draft))
  }
  if kinds.contains(.requestCharityCare) || charityCareLetter(view: view, today: today).body != nil {
    let draft = charityCareLetter(view: view, today: today)
    if draft.body != nil || view.profile.state == "WA" {
      steps.append(step(.requestCharityCare, draft: draft))
    }
  }
  if kinds.contains(.disputeProviderBill) {
    steps.append(step(.disputeProviderBill, draft: disputeProviderLetter(view: view, today: today)))
  }
  if gfe?.applies == .yes || gfe?.applies == .maybe {
    steps.append(step(.gfeDispute, draft: gfeDisputeLetter(view: view, today: today)))
  }
  if nsa?.applies == .yes || nsa?.applies == .maybe {
    steps.append(step(.nsaComplaint, draft: nsaInquiryLetter(view: view, today: today)))
  }
  if view.documents.contains(where: { $0.kind == .denial }) {
    steps.append(step(.appealInsurerDenial, draft: appealDenialLetter(view: view, today: today)))
  }
  return steps
}

public struct NextStep: Sendable, Equatable, Identifiable {
  public var id: ActionKind { kind }
  public var kind: ActionKind
  public var title: String
  public var detail: String
  public var letterReady: Bool
  public var missingFacts: [String]

  public init(kind: ActionKind, title: String, detail: String, letterReady: Bool, missingFacts: [String]) {
    self.kind = kind
    self.title = title
    self.detail = detail
    self.letterReady = letterReady
    self.missingFacts = missingFacts
  }
}

private func step(_ kind: ActionKind, draft: LetterDraft) -> NextStep {
  let copy = actionCopy(kind)
  let ready = draft.body != nil
  let detail: String
  if ready {
    detail = copy.detail
  } else if draft.missingFacts.isEmpty {
    detail = "The letter for this step is not ready."
  } else {
    detail = "Letter not ready. Still needed: \(draft.missingFacts.joined(separator: ", "))."
  }
  return NextStep(
    kind: kind,
    title: copy.title,
    detail: detail,
    letterReady: ready,
    missingFacts: draft.missingFacts
  )
}

private func actionCopy(_ kind: ActionKind) -> (title: String, detail: String) {
  switch kind {
  case .requestItemizedBill:
    return ("Ask for an itemized bill", "Ask the provider for every charge on its own line, with the code, the date, and the amount.")
  case .requestCharityCare:
    return ("Ask the hospital about charity care", "Ask for the charity care application. The hospital checks income. This screen is not an approval.")
  case .disputeProviderBill:
    return ("Question a charge with the provider", "Ask the billing office about the charge, and keep a copy of what you sent.")
  case .appealInsurerDenial:
    return ("Appeal a denial with the insurer", "An appeal needs the denial reason and the deadline.")
  case .nsaComplaint:
    return ("Ask about a surprise bill", "Federal surprise-bill rules depend on the kind of visit and the network. Confirm the facts before you file.")
  case .gfeDispute:
    return ("Compare the bill with your good faith estimate", "If you did not use insurance, a bill at least $400 over the estimate may qualify for a federal dispute.")
  }
}

private func billedTotal(_ view: CaseView) -> Int? {
  for extraction in view.extractions {
    if let billed = extraction.totals?.billedCents { return billed }
  }
  if !view.lines.isEmpty, view.lines.allSatisfy({ $0.billedCents != nil }) {
    return view.lines.reduce(0) { $0 + ($1.billedCents ?? 0) }
  }
  return nil
}

private func careSettingWords(_ setting: CareSetting) -> String {
  switch setting {
  case .emergency: return "emergency care"
  case .scheduled: return "scheduled care"
  case .groundAmbulance: return "ground ambulance"
  case .unknown: return "visit type not confirmed"
  }
}

private func networkWords(_ network: NetworkStatus) -> String {
  switch network {
  case .in: return "in network"
  case .out: return "out of network"
  case .unknown: return "network not confirmed"
  }
}

private func disputeFindings(_ view: CaseView) -> [Finding] {
  guard let run = view.runs.last else { return [] }
  let supported = run.findings.filter { $0.supportsActions.contains(.disputeProviderBill) }
  return supported.filter { $0.severity == .likelyError } + supported.filter { $0.severity != .likelyError }
}

private func linesFor(_ view: CaseView, _ finding: Finding) -> [ResolvedLine] {
  finding.lineIds.compactMap { id in view.lines.first { $0.id == id } }
}

private func askFor(_ finding: Finding, lines: [ResolvedLine]) -> String {
  let listed = lines.map(lineSentence).joined(separator: "\n")
  if finding.category == "duplicate" && finding.severity == .likelyError {
    let extra = finding.possibleErrorCents.map { " If one of them is a copy, please remove the extra \(formatCents($0))." } ?? ""
    return "\(finding.title)\n\(listed)\nPlease tell me if one of these lines is a copy.\(extra)"
  }
  if finding.category == "duplicate" {
    return "\(finding.title)\n\(listed)\nPlease read these lines back from the page. I am not asking you to remove a charge until that is confirmed."
  }
  if finding.category == "math" { return finding.explanation }
  if finding.category == "above_medicare_baseline" { return "\(listed)\n\(finding.explanation)" }
  return "\(finding.title)\n\(listed)\n\(finding.explanation)".trimmingCharacters(in: .whitespacesAndNewlines)
}

private func callLine(_ finding: Finding, lines: [ResolvedLine]) -> String {
  let listed = lines.map(lineSentence).joined(separator: " ")
  if finding.category == "duplicate" && finding.severity == .likelyError {
    let extra = finding.possibleErrorCents.map { " The extra charge is \(formatCents($0))." } ?? ""
    return "\(listed) Ask if one line is a copy.\(extra)"
  }
  if finding.category == "duplicate" {
    return "\(listed) Ask them to read these lines back. Do not ask them to remove a charge until the page is clear."
  }
  if finding.category == "math" {
    return "The lines do not add up to the printed total. Ask which number is right."
  }
  if finding.category == "above_medicare_baseline" {
    return "\(listed) \(finding.title) Ask for the contracted rate or the discount. A higher list price is not, by itself, proof of a billing error."
  }
  return "\(listed) \(finding.title)"
}

private func lineSentence(_ line: ResolvedLine) -> String {
  let code = line.code.map { "code \($0.value)" } ?? "no code printed"
  let date = line.dateOfService ?? "date not printed"
  let amount = line.billedCents.map(formatCents) ?? "amount not printed"
  return "Line \(line.lineNumber), \(date), \(code), \(amount)."
}

private func accountBlock(_ view: CaseView) -> String {
  let account = view.episode.accountRef ?? "the account number on the bill I received"
  let dates = view.episode.serviceStart ?? "the dates on my bill"
  return "Account: \(account)\nDates of service: \(dates)"
}
