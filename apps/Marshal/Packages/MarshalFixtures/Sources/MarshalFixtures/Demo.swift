import Foundation
import MarshalAnalyze
import MarshalRecords

public let sampleSchedule = FeeSchedule(
  id: "sample-2026",
  citation: Citation(
    title: "Marshal sample fee schedule",
    publisher: "Marshal fixtures",
    url: "fixture://sample-fee-schedule",
    version: "sample-2026",
    effectiveFrom: "2026-01-01",
    effectiveTo: "2026-12-31"
  ),
  zipToLocality: ["98101": "wa-seattle"],
  rows: [
    FeeRow(code: "99283", year: 2026, locality: "wa-seattle", setting: .facility, amountCents: 15_000),
    FeeRow(code: "99283", year: 2026, locality: "national", setting: .facility, amountCents: 14_000),
    FeeRow(code: "71046", year: 2026, locality: "wa-seattle", setting: .facility, amountCents: 8_000),
    FeeRow(code: "71046", year: 2026, locality: "national", setting: .facility, amountCents: 7_000),
    FeeRow(code: "70450", year: 2026, locality: "wa-seattle", setting: .facility, amountCents: 20_000),
    FeeRow(code: "70450", year: 2026, locality: "national", setting: .facility, amountCents: 18_000),
  ]
)

public let demoDirectory = HospitalDirectory(
  version: "demo-2026",
  citation: Citation(
    title: "Demo hospital tiers",
    publisher: "Marshal fixtures",
    url: "fixture://demo-hospitals",
    version: "demo-2026",
    effectiveFrom: "2026-01-01"
  )
) { hospitalId in
  switch hospitalId {
  case "demo-northwater": return .tier1
  case "demo-smalltown": return .tier2
  default: return nil
  }
}

public let demoBill = """
DOCUMENT itemized_bill
PROVIDER Northwater Hospital
FACILITY Northwater Hospital
ACCOUNT A-100
SERVICE 2026-03-02
ZIP 98101
HOSPITAL demo-northwater
FACILITY_KIND hospital
TOTAL 301000
DUE 18000
PATIENT 18000
LINE 1 2026-03-02 99283 "Emergency visit, moderate" 1 45000
LINE 2 2026-03-02 71046 "Chest x-ray, two views" 1 8000
LINE 3 2026-03-02 71046 "Chest x-ray, two views" 1 8000
LINE 4 2026-03-02 70450 "CT scan, head" 1 240000
"""

public func demoAnalyzers() -> [any Analyzer] {
  [
    ItemizedBillAnalyzer(),
    ConfidenceAnalyzer(),
    DuplicateAnalyzer(),
    MathAnalyzer(),
    MedicareAnalyzer(schedule: sampleSchedule),
    CharityCareAnalyzer(directory: demoDirectory),
    FederalAnalyzer(),
    EobMatchAnalyzer(),
  ]
}

public func loadDemoLibrary() async throws -> Library {
  let library = try await Library.create(store: MemoryStore())
  try await library.setProfile(
    HouseholdProfile(
      state: "WA",
      householdSize: 2,
      annualIncomeCents: 5_410_000,
      coverage: .fullyInsured
    )
  )
  let caseId = try await ingestTextBill(library: library, text: demoBill)
  _ = try await library.updateEpisode(
    caseId: caseId,
    episode: Episode(careSetting: .emergency, network: .out)
  )
  _ = try await analyzeCase(library: library, caseId: caseId, analyzers: demoAnalyzers(), today: "2026-04-02")
  return library
}

public func ingestTextBill(library: Library, text: String) async throws -> String {
  let parsed = try parseBillText(text)
  let added = try await library.addDocument(
    kind: parsed.kind,
    filename: "bill.txt",
    mime: "text/plain",
    bytes: Data(text.utf8),
    episode: parsed.episode
  )
  _ = try await library.saveExtraction(
    caseId: added.caseId,
    documentId: added.document.id,
    method: .text,
    totals: parsed.totals,
    lines: parsed.lines
  )
  return added.caseId
}
