import XCTest
import MarshalAnalyze
import MarshalRecords

final class MedicareRatesTests: XCTestCase {
  private let schedule = FeeSchedule(
    id: "test-schedule",
    citation: Citation(
      title: "Test fee schedule",
      publisher: "Marshal fixtures",
      url: "fixture://test-fees",
      version: "test",
      effectiveFrom: "2026-01-01"
    ),
    zipToLocality: ["98101": "wa-seattle"],
    localityMarkups: [
      "wa-seattle": 2.8,
      "national": 2.5,
    ],
    rows: [
      FeeRow(code: "70450", year: 2026, locality: "wa-seattle", setting: .facility, amountCents: 20_000),
      FeeRow(code: "70450", year: 2026, locality: "national", setting: .facility, amountCents: 18_000),
    ]
  )

  func testLocalRateAppliesMarkup() {
    let match = lookupRate(schedule, code: "70450", year: 2026, zip: "98101", setting: .facility)
    XCTAssertEqual(match?.matchQuality, .localityAdjusted)
    XCTAssertEqual(match?.amountCents, 20_000)
    XCTAssertEqual(match?.marketCents, 56_000)
    XCTAssertEqual(match?.markupMultiplier, 2.8)
  }

  func testWideGapUsesMarketEstimate() {
    let view = caseView(zip: "98101", billedCents: 240_000)
    let output = MedicareAnalyzer(schedule: schedule).run(AnalysisInput(view: view, now: "2026-04-02"))
    XCTAssertTrue(output.findings?.contains { $0.category == "above_medicare_baseline" } == true)
    XCTAssertEqual(output.benchmarks?.first?.marketCents, 56_000)
    XCTAssertEqual(output.benchmarks?.first?.billedToMarket, 4.29)
  }

  func testNationalRateSkipsWideGapWithoutZip() {
    let view = caseView(zip: nil, billedCents: 240_000)
    let output = MedicareAnalyzer(schedule: schedule).run(AnalysisInput(view: view, now: "2026-04-02"))
    XCTAssertEqual(output.benchmarks?.first?.matchQuality, .nationalUnadjusted)
    XCTAssertEqual(output.benchmarks?.first?.marketCents, 45_000)
    XCTAssertEqual(output.findings?.count ?? 0, 0)
  }

  private func caseView(zip: String?, billedCents: Int) -> CaseView {
    CaseView(
      caseId: "c1",
      episode: Episode(serviceStart: "2026-03-02", zip: zip, facilityKind: .hospital),
      profile: HouseholdProfile(coverage: .unknown),
      documents: [],
      pages: [],
      lines: [
        ResolvedLine(
          from: LineItem(
            id: "doc:L1",
            documentId: "doc",
            extractionId: "ext",
            lineNumber: 1,
            dateOfService: "2026-03-02",
            code: CodeRef(system: .CPT, value: "70450"),
            descriptionFromBill: "CT scan, head",
            units: 1,
            billedCents: billedCents,
            confidence: .high
          )
        ),
      ],
      extractions: [],
      assertions: [],
      runs: [],
      actions: [],
      jobs: [],
      disclosures: [],
      status: .readyToAnalyze
    )
  }
}
