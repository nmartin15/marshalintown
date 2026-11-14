import MarshalRecords

public enum HospitalTier: String, Sendable {
  case tier1
  case tier2
}

public struct HospitalDirectory: Sendable {
  public var version: String
  public var citation: Citation
  public var lookup: @Sendable (String) -> HospitalTier?

  public init(version: String, citation: Citation, lookup: @escaping @Sendable (String) -> HospitalTier?) {
    self.version = version
    self.citation = citation
    self.lookup = lookup
  }
}

public let fpl2026 = Citation(
  title: "Annual update of the HHS poverty guidelines",
  publisher: "U.S. Department of Health and Human Services",
  url: "https://www.govinfo.gov/content/pkg/FR-2026-01-15/html/2026-00755.htm",
  version: "2026 poverty guidelines, 91 FR 1797",
  effectiveFrom: "2026-01-13"
)

public let rcwCharity = Citation(
  title: "Charity care — prohibited and required hospital practices",
  publisher: "Washington State Legislature",
  url: "https://app.leg.wa.gov/RCW/default.aspx?cite=70.170.060",
  version: "RCW 70.170.060",
  effectiveFrom: "2022-07-01"
)

public let dohCharity = Citation(
  title: "Hospital patient information and charity care",
  publisher: "Washington State Department of Health",
  url: "https://doh.wa.gov/data-and-statistical-reports/healthcare-washington/hospital-and-patient-data/hospital-patient-information-and-charity-care",
  version: "DOH charity care guidance reviewed 2026-10-31",
  effectiveFrom: "2022-07-01"
)

private let fpl2026Cents = [0, 1_596_000, 2_164_000, 2_732_000, 3_300_000, 3_868_000, 4_436_000, 5_004_000, 5_572_000]
private let fpl2026Extra = 568_000

public func povertyGuidelineCents(year: Int, householdSize: Int) -> Int? {
  guard year == 2026, householdSize >= 1 else { return nil }
  if householdSize <= 8 { return fpl2026Cents[householdSize] }
  return fpl2026Cents[8] + (householdSize - 8) * fpl2026Extra
}

public func charityDiscountPercent(tier: HospitalTier, incomeCents: Int, fplCents: Int) -> Int {
  if tier == .tier1 {
    if upTo(incomeCents, fplCents, 300) { return 100 }
    if upTo(incomeCents, fplCents, 350) { return 75 }
    if upTo(incomeCents, fplCents, 400) { return 50 }
    return 0
  }
  if upTo(incomeCents, fplCents, 200) { return 100 }
  if upTo(incomeCents, fplCents, 250) { return 75 }
  if upTo(incomeCents, fplCents, 300) { return 50 }
  return 0
}

public struct CharityCareAnalyzer: Analyzer {
  public let id = "wa-charity-care"
  public let version = "2026.1"
  private let directory: HospitalDirectory

  public init(directory: HospitalDirectory) {
    self.directory = directory
  }

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    let sources = [rcwCharity, dohCharity, fpl2026]
    if let state = input.profile.state, state != "WA" {
      return AnalyzerOutput(
        protections: [
          protection(
            applies: .no,
            explanation:
              "This pack only covers Washington hospital charity care. The household state on the profile is not Washington.",
            sources: sources
          ),
        ]
      )
    }

    guard let facilityKind = input.episode.facilityKind else {
      return AnalyzerOutput(blocked: ["whether this is a hospital bill"])
    }
    if facilityKind != .hospital {
      return AnalyzerOutput(
        protections: [
          protection(
            applies: .no,
            explanation:
              "Washington charity care in this pack is a discount on a hospital bill. It does not apply to an office visit or other non-hospital charge.",
            sources: [rcwCharity, dohCharity]
          ),
        ]
      )
    }

    var missing: [String] = []
    if input.profile.state == nil { missing.append("state") }
    if input.profile.householdSize == nil { missing.append("household size") }
    if input.profile.annualIncomeCents == nil { missing.append("annual household income") }
    if input.episode.serviceStart == nil { missing.append("date of service") }
    if !missing.isEmpty { return AnalyzerOutput(blocked: missing) }

    guard let serviceStart = input.episode.serviceStart else {
      return AnalyzerOutput(blocked: ["date of service"])
    }
    if serviceStart < "2022-07-01" {
      return AnalyzerOutput(
        protections: [
          protection(
            applies: .unknown,
            explanation:
              "Care before July 1, 2022 used an older sliding scale. This pack does not turn that older scale into a percent.",
            sources: [rcwCharity]
          ),
        ]
      )
    }

    let year = Int(serviceStart.prefix(4)) ?? 0
    guard let fpl = povertyGuidelineCents(year: year, householdSize: input.profile.householdSize!) else {
      return AnalyzerOutput(
        protections: [
          protection(
            applies: .unknown,
            explanation:
              "The poverty guidelines loaded in this pack are for 2026. They were not used for a \(year) date of service.",
            sources: [fpl2026, rcwCharity]
          ),
        ]
      )
    }

    let income = input.profile.annualIncomeCents!
    let tier = input.episode.hospitalId.flatMap { directory.lookup($0) }
    let officialDirectory = directory.citation.publisher.contains("Department of Health")
    let directorySources = (tier != nil && !officialDirectory) ? sources + [directory.citation] : sources
    let owed = patientResponsibility(extractions: input.extractions, lines: input.lines)

    guard let tier else {
      let large = charityDiscountPercent(tier: .tier1, incomeCents: income, fplCents: fpl)
      let small = charityDiscountPercent(tier: .tier2, incomeCents: income, fplCents: fpl)
      return AnalyzerOutput(
        protections: [
          protection(
            applies: large == 0 && small == 0 ? .no : .maybe,
            explanation: unknownTierText(large: large, small: small, owed: owed),
            sources: directorySources
          ),
        ]
      )
    }

    let percent = charityDiscountPercent(tier: tier, incomeCents: income, fplCents: fpl)
    let tierLabel = tier == .tier1 ? "large-hospital tier" : "smaller-hospital tier"
    let listNote = officialDirectory
      ? ""
      : " The tier comes from \(directory.citation.title), not the Department of Health hospital list."
    let estimated: Int? = {
      guard let owed, percent != 0 else { return nil }
      return (owed * percent) / 100
    }()
    return AnalyzerOutput(
      protections: [
        protection(
          applies: percent == 0 ? .no : .yes,
          minimumDiscountPercent: percent,
          estimatedDiscountCents: estimated,
          explanation: knownTierText(percent: percent, tierLabel: tierLabel, owed: owed) + listNote,
          sources: directorySources
        ),
      ]
    )
  }
}

private func unknownTierText(large: Int, small: Int, owed: Int?) -> String {
  let owe = owed.map(formatCents) ?? "the amount you owe the hospital"
  if large == 0 && small == 0 {
    return "At the income you entered, Washington does not require a charity care discount. A hospital may still offer one. This is based on \(owe) only when that amount is your patient responsibility. The hospital decides."
  }
  return "The hospital is not on the loaded tier list, so both Washington tiers are shown. A large hospital's minimum is \(large)% of \(owe). A smaller hospital's minimum is \(small)%. \(assetSentence(min(large, small))) You still have to apply. The hospital checks the income and decides."
}

private func knownTierText(percent: Int, tierLabel: String, owed: Int?) -> String {
  if percent == 0 {
    return "At the income you entered, a \(tierLabel) hospital is not required to discount this bill. It may still offer help. Ask for the application."
  }
  let owe = owed.map(formatCents) ?? "the amount you owe the hospital. This document does not show that amount"
  let estimate = owed.map { " That comes to about \(formatCents(($0 * percent) / 100))." } ?? ""
  return "Based on the income and household size you entered, a \(tierLabel) hospital must discount at least \(percent)% of \(owe).\(estimate) \(assetSentence(percent)) This is for medically necessary hospital care after insurance. You still apply, and the hospital checks the income."
    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
}

private func assetSentence(_ percent: Int) -> String {
  if percent == 100 || percent == 0 {
    return "This income band does not use the asset reduction in the statute."
  }
  return "In this income band the hospital may lower the discount because of assets, if its public policy says how."
}

private func patientResponsibility(extractions: [ExtractionRecord], lines: [ResolvedLine]) -> Int? {
  if !lines.isEmpty, lines.allSatisfy({ $0.patientResponsibilityCents != nil }) {
    return lines.reduce(0) { $0 + ($1.patientResponsibilityCents ?? 0) }
  }
  for extraction in extractions {
    if let value = extraction.totals?.patientResponsibilityCents { return value }
  }
  return nil
}

private func protection(
  applies: Applies,
  title: String = "Washington charity care",
  minimumDiscountPercent: Int? = nil,
  estimatedDiscountCents: Int? = nil,
  explanation: String,
  sources: [Citation]
) -> Protection {
  Protection(
    id: "wa-charity-care",
    applies: applies,
    title: title,
    explanation: explanation,
    minimumDiscountPercent: minimumDiscountPercent,
    estimatedDiscountCents: estimatedDiscountCents,
    sources: sources
  )
}

private func upTo(_ incomeCents: Int, _ fplCents: Int, _ percent: Int) -> Bool {
  incomeCents * 100 <= fplCents * percent
}
