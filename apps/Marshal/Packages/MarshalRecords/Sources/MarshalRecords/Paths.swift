public enum ArchivePaths {
  public static let manifest = "manifest.json"
  public static let profile = "profile.json"
  public static let activity = "activity.jsonl"

  public static func caseFile(_ caseId: String) -> String {
    "cases/\(caseId)/case.json"
  }

  public static func casePrefix(_ caseId: String) -> String {
    "cases/\(caseId)/"
  }

  public static func document(_ caseId: String, _ documentId: String) -> String {
    "cases/\(caseId)/documents/\(documentId).json"
  }

  public static func blob(_ caseId: String, _ documentId: String) -> String {
    "cases/\(caseId)/blobs/\(documentId)"
  }

  public static func pageRecord(_ caseId: String, _ pageId: String) -> String {
    "cases/\(caseId)/pages/\(pageId).json"
  }

  public static func pageBlob(_ caseId: String, _ pageId: String) -> String {
    "cases/\(caseId)/page-blobs/\(pageId)"
  }

  public static func tokens(_ caseId: String, _ extractionId: String) -> String {
    "cases/\(caseId)/ocr/\(extractionId).json"
  }

  public static func extraction(_ caseId: String, _ extractionId: String) -> String {
    "cases/\(caseId)/extractions/\(extractionId).json"
  }

  public static func corrections(_ caseId: String) -> String {
    "cases/\(caseId)/corrections.json"
  }

  public static func assertions(_ caseId: String) -> String {
    "cases/\(caseId)/assertions.json"
  }

  public static func run(_ caseId: String, _ runId: String) -> String {
    "cases/\(caseId)/runs/\(runId).json"
  }

  public static func action(_ caseId: String, _ actionId: String) -> String {
    "cases/\(caseId)/actions/\(actionId).json"
  }

  public static func jobs(_ caseId: String) -> String {
    "cases/\(caseId)/jobs.json"
  }

  public static func disclosures(_ caseId: String) -> String {
    "cases/\(caseId)/disclosures.json"
  }

  public static func lineId(_ documentId: String, _ lineNumber: Int) -> String {
    "\(documentId):L\(lineNumber)"
  }
}
