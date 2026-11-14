import XCTest
import MarshalAnalyze
import MarshalRecords

final class LettersTests: XCTestCase {
  func testGfeLetterNeedsEstimate() {
    let view = bareView(coverage: .selfPay)
    let draft = gfeDisputeLetter(view: view, today: "2026-04-02T00:00:00Z")
    XCTAssertNil(draft.body)
    XCTAssertTrue(draft.missingFacts.contains("the written good faith estimate amount"))
  }

  func testAppealNeedsDenialFacts() {
    var view = bareView(coverage: .fullyInsured)
    view.documents = [
      DocumentRecord(
        id: "d1",
        caseId: view.caseId,
        kind: .denial,
        filename: "denial.pdf",
        mime: "application/pdf",
        byteLength: 1,
        sha256: "x",
        capturedAt: "2026-04-01T00:00:00Z",
        blobPath: "cases/c1/blobs/d1"
      ),
    ]
    view.episode.payerName = "Northwater Health Plan"
    let draft = appealDenialLetter(view: view, today: "2026-04-02T00:00:00Z")
    XCTAssertNil(draft.body)
    XCTAssertTrue(draft.missingFacts.contains("the denial reason printed on the letter"))
    XCTAssertTrue(draft.missingFacts.contains("the appeal deadline"))
  }

  func testNextStepsIncludeDenialEvenWhenLetterNotReady() {
    var view = bareView(coverage: .fullyInsured)
    view.documents = [
      DocumentRecord(
        id: "d1",
        caseId: view.caseId,
        kind: .denial,
        filename: "denial.pdf",
        mime: "application/pdf",
        byteLength: 1,
        sha256: "x",
        capturedAt: "2026-04-01T00:00:00Z",
        blobPath: "cases/c1/blobs/d1"
      ),
    ]
    let steps = nextSteps(for: view)
    let appeal = steps.first { $0.kind == .appealInsurerDenial }
    XCTAssertNotNil(appeal)
    XCTAssertFalse(appeal!.letterReady)
    XCTAssertTrue(appeal!.detail.contains("Letter not ready"))
  }

  private func bareView(coverage: CoverageKind) -> CaseView {
    CaseView(
      caseId: "c1",
      episode: Episode(providerName: "Northwater Hospital", facilityKind: .hospital),
      profile: HouseholdProfile(state: "WA", householdSize: 2, coverage: coverage),
      documents: [],
      pages: [],
      lines: [],
      extractions: [],
      assertions: [],
      runs: [],
      actions: [],
      jobs: [],
      disclosures: [],
      status: .analyzed
    )
  }
}
