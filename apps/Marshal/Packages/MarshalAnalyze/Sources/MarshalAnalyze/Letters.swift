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
