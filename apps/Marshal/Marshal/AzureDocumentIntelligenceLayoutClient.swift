import Foundation
import MarshalAnalyze
import MarshalRecords

/// Azure Document Intelligence `prebuilt-layout` client.
/// Each call must go through `DisclosureGatedLayoutReader` so the disclosure is logged first.
struct AzureDocumentIntelligenceLayoutClient: LayoutOcrClient {
  let vendor = "azure-document-intelligence"
  let model = "prebuilt-layout"
  let endpoint: String
  let apiKey: String
  let session: URLSession
  let apiVersion: String

  init(
    endpoint: String,
    apiKey: String,
    session: URLSession = .shared,
    apiVersion: String = "2024-11-30"
  ) {
    self.endpoint = endpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    self.apiKey = apiKey
    self.session = session
    self.apiVersion = apiVersion
  }

  func readPage(imageData: Data, pageIndex: Int) async throws -> [OcrToken] {
    let analyzeURL = URL(
      string:
        "\(endpoint)/documentintelligence/documentModels/prebuilt-layout:analyze?_overload=analyzeDocument&api-version=\(apiVersion)"
    )!
    var request = URLRequest(url: analyzeURL)
    request.httpMethod = "POST"
    request.setValue(apiKey, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let body: [String: String] = ["base64Source": imageData.base64EncodedString()]
    request.httpBody = try JSONSerialization.data(withJSONObject: body)

    let (_, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
      throw ArchiveError("The layout service did not respond.")
    }
    guard (200 ..< 300).contains(http.statusCode) else {
      throw ArchiveError("The layout service returned \(http.statusCode).")
    }
    guard let location = http.value(forHTTPHeaderField: "Operation-Location"),
          let pollURL = URL(string: location)
    else {
      throw ArchiveError("The layout service did not return a result URL.")
    }

    let analyzeResult = try await pollResult(url: pollURL)
    return tokens(from: analyzeResult, pageIndex: pageIndex)
  }

  private func pollResult(url: URL) async throws -> [String: Any] {
    var attempt = 0
    while attempt < 60 {
      attempt += 1
      var request = URLRequest(url: url)
      request.httpMethod = "GET"
      request.setValue(apiKey, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode) else {
        throw ArchiveError("The layout service poll failed.")
      }
      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
      let status = (json["status"] as? String)?.lowercased() ?? ""
      if status == "succeeded" {
        guard let analyzeResult = json["analyzeResult"] as? [String: Any] else {
          throw ArchiveError("The layout service returned no analyzeResult.")
        }
        return analyzeResult
      }
      if status == "failed" {
        throw ArchiveError("The layout service could not read that page.")
      }
      try await Task.sleep(nanoseconds: 1_000_000_000)
    }
    throw ArchiveError("The layout service took too long.")
  }

  private func tokens(from analyzeResult: [String: Any], pageIndex: Int) -> [OcrToken] {
    guard let pages = analyzeResult["pages"] as? [[String: Any]] else { return [] }
    var tokens: [OcrToken] = []
    for page in pages {
      let width = (page["width"] as? Double) ?? Double(page["width"] as? Int ?? 1)
      let height = (page["height"] as? Double) ?? Double(page["height"] as? Int ?? 1)
      let unit = (page["unit"] as? String) ?? "pixel"
      let words = page["words"] as? [[String: Any]] ?? []
      for word in words {
        let text = (word["content"] as? String) ?? (word["text"] as? String) ?? ""
        guard !text.isEmpty else { continue }
        let confidence = (word["confidence"] as? Double) ?? 0.8
        let polygon = (word["polygon"] as? [Double]) ?? (word["boundingBox"] as? [Double]) ?? []
        guard let box = normalizedBox(polygon: polygon, pageWidth: width, pageHeight: height, pageIndex: pageIndex, unit: unit)
        else { continue }
        tokens.append(OcrToken(pageIndex: pageIndex, text: text, confidence: confidence, box: box))
      }
    }
    return tokens
  }

  private func normalizedBox(
    polygon: [Double],
    pageWidth: Double,
    pageHeight: Double,
    pageIndex: Int,
    unit: String
  ) -> NormalizedBox? {
    guard polygon.count >= 8, pageWidth > 0, pageHeight > 0 else { return nil }
    var xs: [Double] = []
    var ys: [Double] = []
    for index in stride(from: 0, to: polygon.count - 1, by: 2) {
      xs.append(polygon[index])
      ys.append(polygon[index + 1])
    }
    guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
    // Images use pixels; PDFs may use inches. Either way normalize by page size.
    _ = unit
    return NormalizedBox(
      pageIndex: pageIndex,
      x: minX / pageWidth,
      y: minY / pageHeight,
      width: (maxX - minX) / pageWidth,
      height: (maxY - minY) / pageHeight
    )
  }
}
