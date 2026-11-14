import XCTest
@testable import MarshalRecords

final class LibraryTests: XCTestCase {
  func testCreateAddDocumentAndProject() async throws {
    let store = MemoryStore()
    let library = try await Library.create(store: store)
    let added = try await library.addDocument(
      kind: .itemizedBill,
      filename: "bill.jpg",
      mime: "image/jpeg",
      bytes: Data("hello".utf8),
      episode: Episode(providerName: "Northwater Hospital")
    )
    XCTAssertFalse(added.caseId.isEmpty)

    let page = try await library.addPage(
      caseId: added.caseId,
      documentId: added.document.id,
      filename: "page2.jpg",
      mime: "image/jpeg",
      bytes: Data("page2".utf8)
    )
    XCTAssertEqual(page.index, 2)

    let ids = try await library.listCaseIds()
    XCTAssertEqual(ids, [added.caseId])

    let view = try await library.project(caseId: added.caseId)
    XCTAssertEqual(view.episode.providerName, "Northwater Hospital")
    XCTAssertEqual(view.documents.count, 1)
    XCTAssertEqual(view.pages.count, 2)
    XCTAssertEqual(view.status, .needsExtraction)
  }

  func testFormatCents() {
    XCTAssertEqual(formatCents(18_000), "$180.00")
    XCTAssertEqual(formatCents(301_000), "$3,010.00")
  }

  func testCorrectLineOutranksExtraction() async throws {
    let library = try await Library.create(store: MemoryStore())
    let added = try await library.addDocument(
      kind: .itemizedBill,
      filename: "bill.txt",
      mime: "text/plain",
      bytes: Data("bill".utf8)
    )
    let extraction = try await library.saveExtraction(
      caseId: added.caseId,
      documentId: added.document.id,
      method: .text,
      lines: [
        LineDraft(lineNumber: 1, descriptionFromBill: "Visit", billedCents: 45_000, confidence: .low),
      ]
    )
    let lineId = extraction.lines[0].id
    _ = try await library.correctLine(
      caseId: added.caseId,
      lineId: lineId,
      field: .billedCents,
      value: .number(12_500)
    )
    _ = try await library.correctLine(
      caseId: added.caseId,
      lineId: lineId,
      field: .confidence,
      value: .string("high")
    )
    let view = try await library.project(caseId: added.caseId)
    XCTAssertEqual(view.lines.first?.billedCents, 12_500)
    XCTAssertEqual(view.lines.first?.confidence, .high)
    XCTAssertTrue(view.lines.first?.correctedFields.contains(.billedCents) == true)
  }
}
