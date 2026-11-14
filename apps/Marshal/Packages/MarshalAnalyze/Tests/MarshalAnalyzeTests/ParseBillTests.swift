import XCTest
import MarshalAnalyze
import MarshalRecords

final class ParseBillTests: XCTestCase {
  func testParseDemoBill() throws {
    let text = """
    DOCUMENT itemized_bill
    PROVIDER Northwater Hospital
    TOTAL 301000
    LINE 1 2026-03-02 99283 "Emergency visit, moderate" 1 45000
    """
    let parsed = try parseBillText(text)
    XCTAssertEqual(parsed.kind, .itemizedBill)
    XCTAssertEqual(parsed.episode.providerName, "Northwater Hospital")
    XCTAssertEqual(parsed.totals.billedCents, 301_000)
    XCTAssertEqual(parsed.lines.count, 1)
    XCTAssertEqual(parsed.lines[0].code?.value, "99283")
  }
}
