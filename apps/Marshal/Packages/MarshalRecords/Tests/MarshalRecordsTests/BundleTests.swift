import XCTest
@testable import MarshalRecords

final class BundleTests: XCTestCase {
  func testPlainRoundTrip() async throws {
    let library = try await Library.create(store: MemoryStore())
    _ = try await library.addDocument(
      kind: .itemizedBill,
      filename: "bill.txt",
      mime: "text/plain",
      bytes: Data("hello".utf8),
      episode: Episode(providerName: "Northwater Hospital")
    )
    let exported = try await library.exportBundle()
    XCTAssertEqual(exported.encryption, "none")

    let store = MemoryStore()
    let opened = try await Library.importLibrary(bundle: exported, store: store)
    let ids = try await opened.listCaseIds()
    XCTAssertEqual(ids.count, 1)
    let view = try await opened.project(caseId: ids[0])
    XCTAssertEqual(view.episode.providerName, "Northwater Hospital")
  }

  func testSealedRoundTripAndWrongPassphrase() async throws {
    let library = try await Library.create(store: MemoryStore())
    _ = try await library.addDocument(
      kind: .summaryBill,
      filename: "bill.jpg",
      mime: "image/jpeg",
      bytes: Data([0x01, 0x02, 0x03])
    )
    let sealed = try await library.exportBundle(passphrase: "correct horse")
    XCTAssertEqual(sealed.encryption, "passphrase-aes-gcm-v1")

    await XCTAssertThrowsErrorAsync {
      _ = try await Library.importLibrary(bundle: sealed, store: MemoryStore(), passphrase: "wrong")
    }

    let opened = try await Library.importLibrary(bundle: sealed, store: MemoryStore(), passphrase: "correct horse")
    let ids = try await opened.listCaseIds()
    XCTAssertEqual(ids.count, 1)
  }
}

private func XCTAssertThrowsErrorAsync(
  _ expression: @escaping () async throws -> Void,
  file: StaticString = #filePath,
  line: UInt = #line
) async {
  do {
    try await expression()
    XCTFail("Expected an error", file: file, line: line)
  } catch {
    // expected
  }
}
