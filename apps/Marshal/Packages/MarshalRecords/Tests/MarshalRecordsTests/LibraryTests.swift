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

  func testUpdateDocumentKind() async throws {
    let library = try await Library.create(store: MemoryStore())
    let added = try await library.addDocument(
      kind: .unknown,
      filename: "bill.jpg",
      mime: "image/jpeg",
      bytes: Data("hello".utf8)
    )
    _ = try await library.saveExtraction(
      caseId: added.caseId,
      documentId: added.document.id,
      method: .text,
      lines: []
    )
    let updated = try await library.updateDocumentKind(
      caseId: added.caseId,
      documentId: added.document.id,
      kind: .summaryBill
    )
    XCTAssertEqual(updated.kind, .summaryBill)
    let view = try await library.project(caseId: added.caseId)
    XCTAssertEqual(view.documents.first?.kind, .summaryBill)
    XCTAssertEqual(view.status, .needsItemizedBill)
  }

  func testRecordDisclosure() async throws {
    let library = try await Library.create(store: MemoryStore())
    let added = try await library.addDocument(
      kind: .itemizedBill,
      filename: "bill.jpg",
      mime: "image/jpeg",
      bytes: Data("page".utf8)
    )
    let disclosure = try await library.recordDisclosure(
      caseId: added.caseId,
      vendor: "azure-document-intelligence",
      purpose: "layout_ocr_page",
      categories: ["bill_page_image"],
      documentIds: [added.document.id]
    )
    XCTAssertEqual(disclosure.vendor, "azure-document-intelligence")
    let view = try await library.project(caseId: added.caseId)
    XCTAssertEqual(view.disclosures.count, 1)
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
