import Foundation
import MarshalRecords

/// A layout OCR vendor that returns printed words with boxes. It does not invent digits.
public protocol LayoutOcrClient: Sendable {
  var vendor: String { get }
  var model: String { get }
  func readPage(imageData: Data, pageIndex: Int) async throws -> [OcrToken]
}

/// Records a disclosure, then sends one page. Callers must use this path for any vendor that leaves the phone.
public struct DisclosureGatedLayoutReader: Sendable {
  private let library: Library
  private let client: any LayoutOcrClient

  public init(library: Library, client: any LayoutOcrClient) {
    self.library = library
    self.client = client
  }

  public func readPage(
    caseId: String,
    documentId: String,
    imageData: Data,
    pageIndex: Int
  ) async throws -> (tokens: [OcrToken], disclosure: Disclosure) {
    let disclosure = try await library.recordDisclosure(
      caseId: caseId,
      vendor: client.vendor,
      purpose: "layout_ocr_page",
      categories: ["bill_page_image", "ocr_tokens"],
      documentIds: [documentId]
    )
    let tokens = try await client.readPage(imageData: imageData, pageIndex: pageIndex)
    return (tokens, disclosure)
  }
}

/// Test double that returns canned tokens and records whether it was invoked.
public final class FixtureLayoutOcrClient: LayoutOcrClient, @unchecked Sendable {
  public let vendor = "fixture-layout"
  public let model = "fixture-v1"
  public private(set) var callCount = 0
  public var onRead: (@Sendable () -> Void)?
  private let tokens: [OcrToken]

  public init(tokens: [OcrToken]) {
    self.tokens = tokens
  }

  public func readPage(imageData: Data, pageIndex: Int) async throws -> [OcrToken] {
    callCount += 1
    onRead?()
    return tokens.map { token in
      var copy = token
      // Keep caller page index when the fixture used a placeholder.
      if copy.pageIndex == 0 || copy.pageIndex == 1 {
        copy = OcrToken(
          pageIndex: pageIndex,
          text: copy.text,
          confidence: copy.confidence,
          box: NormalizedBox(
            pageIndex: pageIndex,
            x: copy.box.x,
            y: copy.box.y,
            width: copy.box.width,
            height: copy.box.height
          )
        )
      }
      return copy
    }
  }
}
