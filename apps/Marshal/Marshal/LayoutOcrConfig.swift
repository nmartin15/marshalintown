import Foundation
import MarshalAnalyze

/// Optional Azure Document Intelligence credentials for cloud layout OCR.
/// Set Info.plist keys `MarshalLayoutOcrEndpoint` and `MarshalLayoutOcrKey`, or UserDefaults of the same names.
/// When missing, the phone stays on Apple Vision and never offers a cloud send.
enum LayoutOcrConfig {
  static var isConfigured: Bool {
    credentials() != nil
  }

  static func credentials() -> (endpoint: String, key: String)? {
    let defaults = UserDefaults.standard
    let endpoint =
      defaults.string(forKey: "MarshalLayoutOcrEndpoint")
      ?? Bundle.main.object(forInfoDictionaryKey: "MarshalLayoutOcrEndpoint") as? String
    let key =
      defaults.string(forKey: "MarshalLayoutOcrKey")
      ?? Bundle.main.object(forInfoDictionaryKey: "MarshalLayoutOcrKey") as? String
    guard let endpoint, let key,
          !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    return (endpoint.trimmingCharacters(in: .whitespacesAndNewlines), key.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  static func makeClient() -> (any LayoutOcrClient)? {
    guard let credentials = credentials() else { return nil }
    return AzureDocumentIntelligenceLayoutClient(endpoint: credentials.endpoint, apiKey: credentials.key)
  }
}
