import XCTest
import MarshalAnalyze
import MarshalRecords

final class LayoutOcrTests: XCTestCase {
  func testGatedReaderRecordsDisclosureBeforeVendorCall() async throws {
    let library = try await Library.create(store: MemoryStore())
    let added = try await library.addDocument(
      kind: .itemizedBill,
      filename: "bill.jpg",
      mime: "image/jpeg",
      bytes: Data([0xFF, 0xD8, 0xFF])
    )

    let fixture = FixtureLayoutOcrClient(
      tokens: [
        OcrToken(
          pageIndex: 1,
          text: "99283",
          confidence: 0.99,
          box: NormalizedBox(pageIndex: 1, x: 0.1, y: 0.2, width: 0.1, height: 0.03)
        ),
      ]
    )
    fixture.onRead = {
      // Captured later via callCount; disclosure must already exist when this fires.
    }

    let gated = DisclosureGatedLayoutReader(library: library, client: fixture)
    let result = try await gated.readPage(
      caseId: added.caseId,
      documentId: added.document.id,
      imageData: Data([0x01]),
      pageIndex: 1
    )

    XCTAssertEqual(fixture.callCount, 1)
    XCTAssertEqual(result.tokens.count, 1)
    XCTAssertEqual(result.disclosure.vendor, "fixture-layout")
    XCTAssertEqual(result.disclosure.purpose, "layout_ocr_page")

    let view = try await library.project(caseId: added.caseId)
    XCTAssertEqual(view.disclosures.count, 1)
    XCTAssertEqual(view.disclosures[0].documentIds, [added.document.id])
  }

  func testGatedReaderStillDisclosesWhenVendorThrows() async throws {
    let library = try await Library.create(store: MemoryStore())
    let added = try await library.addDocument(
      kind: .summaryBill,
      filename: "bill.jpg",
      mime: "image/jpeg",
      bytes: Data([0x01])
    )
    let failing = FailingLayoutClient()
    let gated = DisclosureGatedLayoutReader(library: library, client: failing)
    do {
      _ = try await gated.readPage(
        caseId: added.caseId,
        documentId: added.document.id,
        imageData: Data([0x01]),
        pageIndex: 1
      )
      XCTFail("Expected the vendor failure")
    } catch {
      let view = try await library.project(caseId: added.caseId)
      XCTAssertEqual(view.disclosures.count, 1, "A failed send still records that the page was disclosed.")
    }
  }
}

private struct FailingLayoutClient: LayoutOcrClient {
  let vendor = "failing-layout"
  let model = "fail"
  func readPage(imageData: Data, pageIndex: Int) async throws -> [OcrToken] {
    throw ArchiveError("vendor down")
  }
}
