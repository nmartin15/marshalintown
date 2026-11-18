import MarshalRecords

public let cmsPublisher = "Centers for Medicare & Medicaid Services"
public let wideGapRatio = 3.0

public enum FeeSetting: String, Sendable {
  case nonFacility = "non_facility"
  case facility
}

public struct FeeRow: Sendable {
  public var code: String
  public var year: Int
  public var locality: String
  public var setting: FeeSetting
  public var amountCents: Int

  public init(code: String, year: Int, locality: String, setting: FeeSetting, amountCents: Int) {
    self.code = code
    self.year = year
    self.locality = locality
    self.setting = setting
    self.amountCents = amountCents
  }
}

public struct FeeSchedule: Sendable {
  public var id: String
  public var citation: Citation
  public var zipToLocality: [String: String]
  public var localityMarkups: [String: Double]
  public var rows: [FeeRow]

  public init(
    id: String,
    citation: Citation,
    zipToLocality: [String: String],
    localityMarkups: [String: Double],
    rows: [FeeRow]
  ) {
    self.id = id
    self.citation = citation
    self.zipToLocality = zipToLocality
    self.localityMarkups = localityMarkups
    self.rows = rows
  }
}

public struct RateMatch: Sendable {
  public var amountCents: Int
  public var marketCents: Int
  public var markupMultiplier: Double
  public var locality: String
  public var year: Int
  public var matchQuality: Benchmark.MatchQuality
  public var limitations: [String]
}

public func lookupRate(
  _ schedule: FeeSchedule,
  code: String,
  year: Int,
  zip: String?,
  setting: FeeSetting?
) -> RateMatch? {
  let locality = zip.flatMap { schedule.zipToLocality[$0] }
  if let locality, let setting,
     let row = findRow(schedule, code: code, year: year, locality: locality, setting: setting)
  {
    return withMarkup(
      schedule,
      amountCents: row.amountCents,
      locality: locality,
      year: year,
      matchQuality: .localityAdjusted,
      limitations: []
    )
  }
  guard let setting else { return nil }
  guard let national = findRow(schedule, code: code, year: year, locality: "national", setting: setting) else {
    return nil
  }
  var limitations = ["This is a national figure. A local Medicare rate can differ."]
  if locality == nil, zip != nil {
    limitations.append("This ZIP is not in the loaded locality map.")
  }
  if zip == nil {
    limitations.append("No ZIP was entered, so the local rate was not used.")
  }
  return withMarkup(
    schedule,
    amountCents: national.amountCents,
    locality: "national",
    year: year,
    matchQuality: .nationalUnadjusted,
    limitations: limitations
  )
}

public struct MedicareAnalyzer: Analyzer {
  public let id = "medicare-pfs"
  public let version: String
  private let schedule: FeeSchedule

  public init(schedule: FeeSchedule) {
    self.schedule = schedule
    self.version = schedule.id
  }

  public func run(_ input: AnalysisInput) -> AnalyzerOutput {
    let setting = settingFromFacility(input.episode.facilityKind)
    let year = yearFrom(input.episode.serviceStart)
    var benchmarks: [Benchmark] = []
    var findings: [Finding] = []
    let isCms = schedule.citation.publisher == cmsPublisher
    let rateName = isCms ? "Medicare" : "the loaded benchmark"

    for line in input.lines {
      guard let code = line.code else {
        benchmarks.append(
          Benchmark(
            lineId: line.id,
            status: .notApplicable,
            matchQuality: .none,
            limitations: ["This line has no printed code, so it was not compared."],
            source: schedule.citation
          )
        )
        continue
      }
      if fieldConfidence(line, .billedCents) == .low || fieldConfidence(line, .code) == .low {
        benchmarks.append(
          Benchmark(
            lineId: line.id,
            status: .notApplicable,
            schedule: "medicare_pfs",
            year: year,
            matchQuality: .none,
            limitations: ["A number or a code on this line was hard to read, so it was not compared."],
            source: schedule.citation
          )
        )
        continue
      }
      guard let year, let setting else {
        var limitations: [String] = []
        if year == nil { limitations.append("The date of service is missing, so no fee-schedule year was selected.") }
        if setting == nil {
          limitations.append("The care setting is missing, so a facility rate and an office rate were not guessed.")
        }
        benchmarks.append(
          Benchmark(
            lineId: line.id,
            status: .notApplicable,
            schedule: "medicare_pfs",
            matchQuality: .none,
            limitations: limitations,
            source: schedule.citation
          )
        )
        continue
      }
      let match = lookupRate(schedule, code: code.value, year: year, zip: input.episode.zip, setting: setting)
      guard let match else {
        benchmarks.append(
          Benchmark(
            lineId: line.id,
            status: .unmatched,
            schedule: "medicare_pfs",
            year: year,
            matchQuality: .none,
            limitations: ["Code \(code.value) is not in \(schedule.citation.title)."],
            source: schedule.citation
          )
        )
        continue
      }
      guard let billed = line.billedCents else {
        benchmarks.append(
          Benchmark(
            lineId: line.id,
            status: .unmatched,
            schedule: "medicare_pfs",
            year: year,
            matchQuality: .none,
            limitations: ["The billed amount is missing."],
            source: schedule.citation
          )
        )
        continue
      }
      let billedToMedicare = (Double(billed) / Double(match.amountCents) * 100).rounded() / 100
      let billedToMarket = (Double(billed) / Double(match.marketCents) * 100).rounded() / 100
      benchmarks.append(
        Benchmark(
          lineId: line.id,
          status: .matched,
          schedule: "medicare_pfs",
          locality: match.locality,
          year: year,
          medicareCents: match.amountCents,
          billedToMedicare: billedToMedicare,
          marketCents: match.marketCents,
          billedToMarket: billedToMarket,
          markupMultiplier: match.markupMultiplier,
          matchQuality: match.matchQuality,
          limitations: match.limitations,
          source: schedule.citation
        )
      )
      if match.matchQuality == .localityAdjusted && billedToMarket >= wideGapRatio {
        findings.append(
          Finding(
            id: "wide-gap-\(line.id)",
            severity: .review,
            category: "above_medicare_baseline",
            lineIds: [line.id],
            title: "This charge is \(billedToMarket) times the typical local estimate.",
            explanation:
              "The bill asks for \(formatCents(billed)). \(sentenceCase(rateName)) lists \(formatCents(match.amountCents)) for code \(code.value) in your area. A synthetic local markup of \(formatMarkup(match.markupMultiplier))× puts a typical estimate at \(formatCents(match.marketCents)). Hospital list prices are often far above a public rate. This gap is not, by itself, proof of a billing error. Ask the provider for the contracted rate or the discount.",
            confidence: .medium,
            confidenceReason: isCms
              ? "The code, year, ZIP, and care setting matched a row in the loaded file. The file may not be your insurer's contract."
              : "The code, year, ZIP, and care setting matched a row in the loaded file. The markup is a Phase 1 fixture, not your insurer's contract.",
            evidence: [
              Evidence(label: "Billed", value: formatCents(billed)),
              Evidence(label: isCms ? "Medicare" : "Benchmark", value: formatCents(match.amountCents)),
              Evidence(label: "Typical local estimate", value: formatCents(match.marketCents)),
              Evidence(label: "File", value: "\(schedule.citation.title) \(schedule.citation.version)"),
            ],
            supportsActions: [.disputeProviderBill],
            sources: [schedule.citation]
          )
        )
      }
    }
    return AnalyzerOutput(findings: findings, benchmarks: benchmarks)
  }
}

private func withMarkup(
  _ schedule: FeeSchedule,
  amountCents: Int,
  locality: String,
  year: Int,
  matchQuality: Benchmark.MatchQuality,
  limitations: [String]
) -> RateMatch {
  let markupMultiplier = markupFor(schedule, locality: locality)
  let marketCents = Int((Double(amountCents) * markupMultiplier).rounded())
  var notes = limitations
  if markupMultiplier != 1 {
    let baseLabel = schedule.citation.publisher == cmsPublisher ? "Medicare" : "the loaded benchmark"
    notes.append(
      "Typical local estimate is \(baseLabel) × \(formatMarkup(markupMultiplier)) for this locality (synthetic Phase 1 markup)."
    )
  }
  return RateMatch(
    amountCents: amountCents,
    marketCents: marketCents,
    markupMultiplier: markupMultiplier,
    locality: locality,
    year: year,
    matchQuality: matchQuality,
    limitations: notes
  )
}

private func markupFor(_ schedule: FeeSchedule, locality: String) -> Double {
  if let local = schedule.localityMarkups[locality], local > 0 { return local }
  if let national = schedule.localityMarkups["national"], national > 0 { return national }
  return 1
}

private func formatMarkup(_ value: Double) -> String {
  if value == value.rounded() { return String(Int(value)) }
  let text = String(format: "%.1f", value)
  return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
}

private func findRow(
  _ schedule: FeeSchedule,
  code: String,
  year: Int,
  locality: String,
  setting: FeeSetting
) -> FeeRow? {
  schedule.rows.first {
    $0.code == code && $0.year == year && $0.locality == locality && $0.setting == setting
  }
}

private func settingFromFacility(_ kind: FacilityKind?) -> FeeSetting? {
  switch kind {
  case .hospital: return .facility
  case .office: return .nonFacility
  default: return nil
  }
}

private func yearFrom(_ serviceStart: String?) -> Int? {
  guard let serviceStart, serviceStart.count >= 10 else { return nil }
  return Int(serviceStart.prefix(4))
}

private func sentenceCase(_ value: String) -> String {
  guard let first = value.first else { return value }
  return String(first).uppercased() + value.dropFirst()
}
