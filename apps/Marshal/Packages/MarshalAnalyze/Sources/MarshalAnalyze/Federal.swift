import MarshalRecords

private let gfeGapCents = 40_000
private let gfeWindowDays = 120

public let gfeRule = Citation(
  title: "Requirements for the patient-provider dispute resolution process",
  publisher: "U.S. Department of Health and Human Services",
  url: "https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-B/part-149/subpart-G/section-149.620",
  version: "45 CFR 149.620",
  effectiveFrom: "2022-01-01"
)

public let nsaOverview = Citation(
  title: "No Surprises Act consumer protections",
  publisher: "Centers for Medicare & Medicaid Services",
  url: "https://www.cms.gov/nosurprises",
  version: "CMS No Surprises overview, reviewed 2026-10-31",
  effectiveFrom: "2022-01-01"
)

public struct FederalAnalyzer: Analyzer {
  public let id = "us-no-surprises"
  public let version = "2026.1"
  public init() {}

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    var protections: [Protection] = []
    var deadlines: [Deadline] = []
    if input.profile.coverage == .unknown {
      return AnalyzerOutput(protections: [], blocked: ["coverage"])
    }

    protections.append(
      balanceBilling(
        coverage: input.profile.coverage,
        setting: input.episode.careSetting,
        network: input.episode.network
      )
    )

    let usedInsurance = latestAssertion(input.assertions, key: "usedInsurance")?.value.boolValue
    let selfPay =
      usedInsurance == false
      || ((input.profile.coverage == .selfPay || input.profile.coverage == .uninsured) && usedInsurance != true)
    let estimate = numberFact(input, key: "goodFaithEstimateCents")
    let billed = billedTotal(input)
    let initialBillDate = stringFact(input, key: "initialBillDate")

    if !selfPay {
      protections.append(
        Protection(
          id: "gfe-dispute",
          applies: .no,
          title: "Good faith estimate dispute",
          explanation:
            "This dispute is for a person who did not use insurance for the visit. The coverage on this case does not show that. If you did not use insurance, say so and enter the written estimate.",
          sources: [gfeRule]
        )
      )
    } else if estimate == nil {
      protections.append(
        Protection(
          id: "gfe-dispute",
          applies: .no,
          title: "Good faith estimate dispute",
          explanation:
            "The federal dispute needs the written good faith estimate. This case does not have one. If the visit was scheduled and you did not get an estimate, you can ask the provider and you can complain to federal officials. You cannot start the $400 dispute without the estimate.",
          sources: [gfeRule, nsaOverview]
        )
      )
    } else if billed == nil {
      return AnalyzerOutput(protections: protections, blocked: ["total billed charges"])
    } else if let billed, let estimate, billed < estimate + gfeGapCents {
      protections.append(
        Protection(
          id: "gfe-dispute",
          applies: .no,
          title: "Good faith estimate dispute",
          explanation:
            "The bill is \(formatCents(billed)). The estimate is \(formatCents(estimate)). The federal dispute starts when the bill is at least $400 over the estimate. This gap is smaller than that.",
          sources: [gfeRule]
        )
      )
    } else if initialBillDate == nil {
      protections.append(
        Protection(
          id: "gfe-dispute",
          applies: .maybe,
          title: "Good faith estimate dispute",
          explanation:
            "The bill is at least $400 over the estimate you entered. You must start the dispute within 120 days of the first bill, and the process has a $25 fee. Enter the bill date to check the window. The fee is subtracted from what you owe if you win.",
          sources: [gfeRule, nsaOverview]
        )
      )
    } else if let initialBillDate {
      let elapsed = daysBetween(initialBillDate, input.now)
      let open = elapsed <= gfeWindowDays
      protections.append(
        Protection(
          id: "gfe-dispute",
          applies: open ? .yes : .no,
          title: "Good faith estimate dispute",
          explanation: open
            ? "The bill is at least $400 over the estimate, and the first bill date is inside 120 days. You can ask for the federal patient-provider dispute. There is a $25 fee. If you win, the fee comes off the amount you owe. This screen does not file it."
            : "The bill is at least $400 over the estimate, and the first bill date is more than 120 days before \(input.now). The federal window looks closed.",
          sources: [gfeRule, nsaOverview]
        )
      )
      if open {
        deadlines.append(
          Deadline(
            id: "gfe-window",
            title: "Good faith estimate dispute deadline",
            dueOn: addDays(initialBillDate, gfeWindowDays),
            reason: "45 CFR 149.620 gives 120 calendar days from the initial bill.",
            sources: [gfeRule]
          )
        )
      }
    }

    return AnalyzerOutput(protections: protections, deadlines: deadlines)
  }
}

private func balanceBilling(
  coverage: CoverageKind,
  setting: CareSetting?,
  network: NetworkStatus?
) -> Protection {
  if setting == .groundAmbulance {
    return Protection(
      id: "nsa-balance-billing",
      applies: .no,
      title: "Surprise bill protection",
      explanation:
        "The No Surprises Act generally does not cover a ground ambulance bill. State rules may still apply. This pack does not include those state rules.",
      sources: [nsaOverview]
    )
  }
  if coverage == .selfPay || coverage == .uninsured {
    return Protection(
      id: "nsa-balance-billing",
      applies: .no,
      title: "Surprise bill protection",
      explanation:
        "The balance-billing ban is for insured visits. A self-pay visit uses the good faith estimate rules instead, when those rules apply.",
      sources: [nsaOverview]
    )
  }
  if coverage == .medicare || coverage == .medicaid {
    return Protection(
      id: "nsa-balance-billing",
      applies: .no,
      title: "Surprise bill protection",
      explanation:
        "This No Surprises Act screen is for commercial insurance. Medicare and Medicaid have their own limits on balance billing. This pack does not apply those program rules.",
      sources: [nsaOverview]
    )
  }
  if setting == .scheduled && network == .in {
    return Protection(
      id: "nsa-balance-billing",
      applies: .no,
      title: "Surprise bill protection",
      explanation:
        "You said this was a scheduled in-network visit. The surprise out-of-network ban would not be the issue on those facts. If an out-of-network clinician billed you anyway, change the network answer.",
      sources: [nsaOverview]
    )
  }
  return Protection(
    id: "nsa-balance-billing",
    applies: .maybe,
    title: "Surprise bill protection",
    explanation:
      "You may be protected if this was emergency care, or if an out-of-network clinician treated you at an in-network facility. Some non-emergency visits can fall outside the ban when you gave written consent. This case does not have enough to say the ban applies. Ground ambulance rides are generally outside it.",
    sources: [nsaOverview]
  )
}

private func numberFact(_ input: AnalysisInput, key: String) -> Int? {
  latestAssertion(input.assertions, key: key)?.value.intValue
}

private func stringFact(_ input: AnalysisInput, key: String) -> String? {
  latestAssertion(input.assertions, key: key)?.value.stringValue
}

private func billedTotal(_ input: AnalysisInput) -> Int? {
  for extraction in input.extractions {
    if let billed = extraction.totals?.billedCents { return billed }
  }
  if !input.lines.isEmpty, input.lines.allSatisfy({ $0.billedCents != nil }) {
    return input.lines.reduce(0) { $0 + ($1.billedCents ?? 0) }
  }
  return nil
}
