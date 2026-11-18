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
  zipToLocality: [
    "98101": "wa-seattle",
    "98104": "wa-seattle",
    "99201": "wa-spokane",
    "98801": "wa-rural",
  ],
  localityMarkups: [
    "wa-seattle": 2.8,
    "wa-spokane": 2.4,
    "wa-rural": 2.2,
    "national": 2.5,
  ],
  rows: sampleFacilityRows([
    // ED E/M — seattle, spokane, rural, national
    ("99281", [8_000, 7_600, 7_200, 7_500]),
    ("99282", [11_000, 10_400, 9_900, 10_200]),
    ("99283", [15_000, 14_200, 13_500, 14_000]),
    ("99284", [22_000, 20_800, 19_800, 20_500]),
    ("99285", [32_000, 30_200, 28_800, 29_500]),
    // Imaging
    ("71046", [8_000, 7_400, 7_000, 7_000]),
    ("70450", [20_000, 18_500, 17_500, 18_000]),
    ("74177", [38_000, 35_500, 33_800, 34_500]),
    ("76700", [12_500, 11_800, 11_200, 11_500]),
    // Labs / cardiac
    ("80053", [2_400, 2_200, 2_100, 2_200]),
    ("85025", [1_800, 1_700, 1_600, 1_650]),
    ("81001", [900, 850, 800, 820]),
    ("84484", [3_600, 3_400, 3_200, 3_300]),
    ("93000", [3_200, 3_000, 2_800, 2_900]),
    // Common ED add-ons
    ("36415", [600, 560, 530, 550]),
    ("96365", [14_000, 13_200, 12_500, 12_800]),
  ])
)

private let sampleLocalities = ["wa-seattle", "wa-spokane", "wa-rural", "national"]

private func sampleFacilityRows(_ rates: [(String, [Int])]) -> [FeeRow] {
  rates.flatMap { code, amounts in
    zip(sampleLocalities, amounts).map { locality, amountCents in
      FeeRow(code: code, year: 2026, locality: locality, setting: .facility, amountCents: amountCents)
    }
  }
}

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
