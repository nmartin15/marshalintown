import XCTest
import MarshalAnalyze
import MarshalRecords

final class MatchLinesTests: XCTestCase {
  func testProposesHighConfidenceCodeAndDateMatch() {
    let bill = line(id: "bill:L1", documentId: "bill", number: 1, code: "99283", date: "2026-03-02", cents: 45_000)
    let eob = line(id: "eob:L1", documentId: "eob", number: 1, code: "99283", date: "2026-03-02", cents: 45_000)
    let view = caseView(documents: [
      doc(id: "bill", kind: .itemizedBill),
      doc(id: "eob", kind: .eob),
    ], lines: [bill, eob])

    let proposals = proposeLineMatches(view)
    XCTAssertEqual(proposals.count, 1)
    XCTAssertEqual(proposals[0].billLineId, "bill:L1")
    XCTAssertEqual(proposals[0].eobLineId, "eob:L1")
    XCTAssertEqual(proposals[0].confidence, .high)
  }

  func testAnalyzerFlagsUnmatchedWhenEobPresent() {
    let bill = line(id: "bill:L1", documentId: "bill", number: 1, code: "99283", date: "2026-03-02", cents: 45_000)
    let eob = line(id: "eob:L1", documentId: "eob", number: 1, code: "71046", date: "2026-03-02", cents: 8_000)
    let view = caseView(documents: [
      doc(id: "bill", kind: .itemizedBill),
      doc(id: "eob", kind: .eob),
    ], lines: [bill, eob])

    let output = EobMatchAnalyzer().run(AnalysisInput(view: view, now: "2026-04-02"))
    XCTAssertTrue(output.findings?.contains(where: { $0.id == "unmatched-eob-lines" }) == true)
  }

  func testAnalyzerFlagsAmountGapOnMatchedLines() {
    let bill = line(id: "bill:L1", documentId: "bill", number: 1, code: "99283", date: "2026-03-02", cents: 45_000)
    let eob = line(id: "eob:L1", documentId: "eob", number: 1, code: "99283", date: "2026-03-02", cents: 20_000)
    let view = caseView(
      documents: [
        doc(id: "bill", kind: .itemizedBill),
        doc(id: "eob", kind: .eob),
      ],
      lines: [bill, eob],
      assertions: [
        Assertion(id: "a1", key: lineMatchAssertionKey(billLineId: "bill:L1"), value: .string("eob:L1"), at: "2026-04-01T00:00:00Z"),
      ]
    )

    let output = EobMatchAnalyzer().run(AnalysisInput(view: view, now: "2026-04-02"))
    XCTAssertTrue(output.findings?.contains(where: { $0.id == "eob-amount-gap-bill:L1" }) == true)
  }

  private func caseView(
    documents: [DocumentRecord],
    lines: [ResolvedLine],
    assertions: [Assertion] = []
  ) -> CaseView {
    CaseView(
      caseId: "c1",
      episode: Episode(providerName: "Northwater Hospital"),
      profile: HouseholdProfile(coverage: .fullyInsured),
      documents: documents,
      pages: [],
      lines: lines,
      extractions: [],
      assertions: assertions,
      runs: [],
      actions: [],
      jobs: [],
      disclosures: [],
      status: .analyzed
    )
  }

  private func doc(id: String, kind: DocumentKind) -> DocumentRecord {
    DocumentRecord(
      id: id,
      caseId: "c1",
      kind: kind,
      filename: "\(id).txt",
      mime: "text/plain",
      byteLength: 1,
      sha256: "x",
      capturedAt: "2026-04-01T00:00:00Z",
      blobPath: "cases/c1/blobs/\(id)"
    )
  }

  private func line(
    id: String,
    documentId: String,
    number: Int,
    code: String,
    date: String,
    cents: Int
  ) -> ResolvedLine {
    ResolvedLine(
      from: LineItem(
        id: id,
        documentId: documentId,
        extractionId: "e1",
        lineNumber: number,
        dateOfService: date,
        code: CodeRef(system: .CPT, value: code),
        descriptionFromBill: code,
        units: 1,
        billedCents: cents,
        confidence: .high
      )
    )
  }
}
