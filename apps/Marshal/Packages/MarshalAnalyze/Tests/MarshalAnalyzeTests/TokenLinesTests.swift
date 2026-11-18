import XCTest
import MarshalAnalyze
import MarshalRecords

final class TokenLinesTests: XCTestCase {
  func testGroupsCodeAndAmountFromRowTokens() {
    let tokens = [
      OcrToken(pageIndex: 1, text: "2026-03-02", confidence: 0.95, box: box(x: 0.05, y: 0.20, w: 0.15, h: 0.03)),
      OcrToken(pageIndex: 1, text: "99283", confidence: 0.92, box: box(x: 0.22, y: 0.20, w: 0.10, h: 0.03)),
      OcrToken(pageIndex: 1, text: "Emergency", confidence: 0.90, box: box(x: 0.35, y: 0.20, w: 0.18, h: 0.03)),
      OcrToken(pageIndex: 1, text: "visit", confidence: 0.90, box: box(x: 0.54, y: 0.20, w: 0.10, h: 0.03)),
      OcrToken(pageIndex: 1, text: "450.00", confidence: 0.94, box: box(x: 0.80, y: 0.20, w: 0.12, h: 0.03)),
      OcrToken(pageIndex: 1, text: "71046", confidence: 0.91, box: box(x: 0.22, y: 0.26, w: 0.10, h: 0.03)),
      OcrToken(pageIndex: 1, text: "80.00", confidence: 0.93, box: box(x: 0.80, y: 0.26, w: 0.10, h: 0.03)),
      OcrToken(pageIndex: 1, text: "Amount due", confidence: 0.88, box: box(x: 0.10, y: 0.80, w: 0.20, h: 0.03)),
      OcrToken(pageIndex: 1, text: "$180.00", confidence: 0.89, box: box(x: 0.80, y: 0.80, w: 0.12, h: 0.03)),
    ]

    let lines = linesFromTokens(tokens)
    XCTAssertEqual(lines.count, 2)
    XCTAssertEqual(lines[0].code?.value, "99283")
    XCTAssertEqual(lines[0].billedCents, 45_000)
    XCTAssertEqual(lines[0].dateOfService, "2026-03-02")
    XCTAssertEqual(lines[1].code?.value, "71046")
    XCTAssertEqual(lines[1].billedCents, 8_000)

    let totals = totalsFromTokens(tokens)
    XCTAssertEqual(totals.amountDueCents, 18_000)
  }

  func testPrefersRightmostMoneyAndSkipsBareZip() {
    let tokens = [
      OcrToken(pageIndex: 1, text: "98101", confidence: 0.9, box: box(x: 0.10, y: 0.12, w: 0.10, h: 0.03)),
      OcrToken(pageIndex: 1, text: "99283", confidence: 0.9, box: box(x: 0.12, y: 0.30, w: 0.10, h: 0.03)),
      OcrToken(pageIndex: 1, text: "2", confidence: 0.9, box: box(x: 0.40, y: 0.30, w: 0.04, h: 0.03)),
      OcrToken(pageIndex: 1, text: "12.00", confidence: 0.85, box: box(x: 0.55, y: 0.30, w: 0.08, h: 0.03)),
      OcrToken(pageIndex: 1, text: "450.00", confidence: 0.95, box: box(x: 0.82, y: 0.30, w: 0.12, h: 0.03)),
      OcrToken(pageIndex: 1, text: "03/02/2026", confidence: 0.9, box: box(x: 0.05, y: 0.30, w: 0.14, h: 0.03)),
    ]
    let lines = linesFromTokens(tokens)
    XCTAssertEqual(lines.count, 1)
    XCTAssertEqual(lines[0].code?.value, "99283")
    XCTAssertEqual(lines[0].billedCents, 45_000)
    XCTAssertEqual(lines[0].dateOfService, "2026-03-02")
    XCTAssertEqual(lines[0].units, 2)
  }

  func testEpisodeHintsPickHospitalAndAccount() {
    let tokens = [
      OcrToken(pageIndex: 1, text: "Northwater Hospital", confidence: 0.9, box: box(x: 0.1, y: 0.05, w: 0.4, h: 0.04)),
      OcrToken(pageIndex: 1, text: "Account", confidence: 0.9, box: box(x: 0.1, y: 0.10, w: 0.15, h: 0.03)),
      OcrToken(pageIndex: 1, text: "A-100", confidence: 0.9, box: box(x: 0.28, y: 0.10, w: 0.12, h: 0.03)),
      OcrToken(pageIndex: 1, text: "98101", confidence: 0.9, box: box(x: 0.1, y: 0.14, w: 0.10, h: 0.03)),
    ]
    let episode = episodeHintsFromTokens(tokens)
    XCTAssertEqual(episode.providerName, "Northwater Hospital")
    XCTAssertEqual(episode.facilityKind, .hospital)
    XCTAssertEqual(episode.accountRef, "A-100")
    XCTAssertEqual(episode.zip, "98101")
  }

  func testDocumentKindHintFromLabels() {
    let tokens = [
      OcrToken(pageIndex: 1, text: "Explanation of Benefits", confidence: 0.9, box: box(x: 0.1, y: 0.05, w: 0.5, h: 0.04)),
      OcrToken(pageIndex: 1, text: "This is not a bill", confidence: 0.9, box: box(x: 0.1, y: 0.12, w: 0.4, h: 0.03)),
    ]
    XCTAssertEqual(documentKindHint(from: tokens), .eob)
  }

  func testDocumentKindHintSummaryFromAmountDue() {
    let tokens = [
      OcrToken(pageIndex: 1, text: "Patient statement", confidence: 0.9, box: box(x: 0.1, y: 0.05, w: 0.4, h: 0.04)),
      OcrToken(pageIndex: 1, text: "Amount due", confidence: 0.9, box: box(x: 0.1, y: 0.40, w: 0.25, h: 0.03)),
      OcrToken(pageIndex: 1, text: "$180.00", confidence: 0.9, box: box(x: 0.7, y: 0.40, w: 0.15, h: 0.03)),
      OcrToken(pageIndex: 1, text: "Please pay", confidence: 0.9, box: box(x: 0.1, y: 0.50, w: 0.2, h: 0.03)),
    ]
    XCTAssertEqual(documentKindHint(from: tokens), .summaryBill)
  }

  func testDocumentKindHintItemizedFromCodedLines() {
    let tokens = [
      OcrToken(pageIndex: 1, text: "Amount due", confidence: 0.9, box: box(x: 0.1, y: 0.80, w: 0.2, h: 0.03)),
      OcrToken(pageIndex: 1, text: "$180.00", confidence: 0.9, box: box(x: 0.7, y: 0.80, w: 0.15, h: 0.03)),
    ]
    let drafts = [
      LineDraft(lineNumber: 1, code: CodeRef(system: .CPT, value: "99283"), billedCents: 45_000, confidence: .high),
      LineDraft(lineNumber: 2, code: CodeRef(system: .CPT, value: "71046"), billedCents: 8_000, confidence: .high),
    ]
    XCTAssertEqual(documentKindHint(from: tokens, lineDrafts: drafts), .itemizedBill)
  }

  private func box(x: Double, y: Double, w: Double, h: Double) -> NormalizedBox {
    NormalizedBox(pageIndex: 1, x: x, y: y, width: w, height: h)
  }
}
