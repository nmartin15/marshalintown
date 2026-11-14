import Foundation
import MarshalRecords

public struct ParsedBill: Sendable {
  public var kind: DocumentKind
  public var episode: Episode
  public var totals: Totals
  public var lines: [LineDraft]
}

public enum BillParseError: Error, LocalizedError {
  case unknownDocumentType(String)
  case unknownLine(String)
  case badLine(String)
  case badInteger(String)
  case empty

  public var errorDescription: String? {
    switch self {
    case .unknownDocumentType(let value): return "Unknown document type \(value)."
    case .unknownLine(let head): return "Unknown bill line: \(head)"
    case .badLine(let line): return "A line could not be read: \(line)"
    case .badInteger(let label): return "\(label) must be a whole number of cents."
    case .empty: return "The bill text did not include any lines."
    }
  }
}

private let kinds: Set<String> = [
  "summary_bill", "itemized_bill", "eob", "good_faith_estimate", "denial", "other", "unknown",
]

public func parseBillText(_ source: String) throws -> ParsedBill {
  var episode = Episode()
  var totals = Totals()
  var lines: [LineDraft] = []
  var kind: DocumentKind = .unknown

  for rawLine in source.split(whereSeparator: \.isNewline) {
    let line = rawLine.trimmingCharacters(in: .whitespaces)
    if line.isEmpty || line.hasPrefix("#") { continue }
    let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
    guard let head = parts.first else { continue }
    let value = parts.dropFirst().joined(separator: " ")
    switch head {
    case "DOCUMENT":
      guard kinds.contains(value), let parsed = DocumentKind(rawValue: value) else {
        throw BillParseError.unknownDocumentType(value)
      }
      kind = parsed
    case "PROVIDER":
      episode.providerName = value
    case "FACILITY":
      episode.facilityName = value
    case "PAYER":
      episode.payerName = value
    case "ACCOUNT":
      episode.accountRef = value
    case "SERVICE":
      episode.serviceStart = value
      episode.serviceEnd = value
    case "ZIP":
      episode.zip = value
    case "HOSPITAL":
      episode.hospitalId = value
    case "FACILITY_KIND":
      episode.facilityKind = FacilityKind(rawValue: value)
    case "TOTAL":
      totals.billedCents = try integer(value, label: "TOTAL")
    case "DUE":
      totals.amountDueCents = try integer(value, label: "DUE")
    case "PATIENT":
      totals.patientResponsibilityCents = try integer(value, label: "PATIENT")
    case "LINE":
      lines.append(try parseLine(line))
    default:
      throw BillParseError.unknownLine(head)
    }
  }

  if lines.isEmpty && kind == .unknown {
    throw BillParseError.empty
  }
  return ParsedBill(kind: kind, episode: episode, totals: totals, lines: lines)
}

private func parseLine(_ line: String) throws -> LineDraft {
  let pattern =
    #"^LINE\s+(\d+)\s+(\d{4}-\d{2}-\d{2})\s+(\S+)\s+"([^"]*)"\s+(\d+(?:\.\d+)?)\s+(\d+)(?:\s+(.+))?$"#
  guard let regex = try? NSRegularExpression(pattern: pattern),
        let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line))
  else {
    throw BillParseError.badLine(line)
  }

  func group(_ index: Int) -> String {
    guard let range = Range(match.range(at: index), in: line) else { return "" }
    return String(line[range])
  }

  let codeValue = group(3)
  let modifierText = group(7)
  let modifiers = modifierText.isEmpty
    ? [String]()
    : modifierText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

  return LineDraft(
    lineNumber: Int(group(1)) ?? 0,
    dateOfService: group(2),
    code: codeValue == "-" ? nil : CodeRef(system: .CPT, value: codeValue, modifiers: modifiers),
    descriptionFromBill: group(4),
    units: Double(group(5)),
    billedCents: Int(group(6)),
    confidence: .high
  )
}

private func integer(_ value: String, label: String) throws -> Int {
  guard value.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }), let number = Int(value) else {
    throw BillParseError.badInteger(label)
  }
  return number
}
