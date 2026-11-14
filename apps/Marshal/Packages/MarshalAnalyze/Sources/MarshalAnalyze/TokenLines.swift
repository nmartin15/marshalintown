import Foundation
import MarshalRecords

/// Groups OCR tokens into bill line drafts using printed text and boxes only.
/// Digits come from tokens; this does not invent amounts or codes.
public func linesFromTokens(_ tokens: [OcrToken], pageIndex: Int = 1) -> [LineDraft] {
  let pageTokens = tokens.filter { $0.pageIndex == pageIndex || (pageIndex == 1 && $0.pageIndex == 0) }
  guard !pageTokens.isEmpty else { return [] }

  let rows = groupRows(pageTokens)
  var drafts: [LineDraft] = []
  var lineNumber = 1

  for row in rows {
    let text = row.map(\.text).joined(separator: " ")
    let amount = firstAmountCents(in: text)
    let code = firstCode(in: text)
    let date = firstDate(in: text)
    guard amount != nil || code != nil else { continue }
    // Totals / due rows feed Totals, not charge lines.
    if code == nil {
      let lower = text.lowercased()
      if lower.contains("due") || lower.contains("balance") || lower.contains("total") || lower.contains("owe") {
        continue
      }
    }

    let reads: [FieldRead] = [
      code.map {
        FieldRead(field: .code, raw: $0.value, confidence: confidence(for: row, matching: $0.value), box: box(for: row, matching: $0.value))
      },
      amount.map { cents in
        let raw = row.map(\.text).first(where: { amountCents(from: $0) == cents }) ?? String(cents)
        return FieldRead(field: .billedCents, raw: raw, confidence: confidence(for: row, matching: raw), box: box(for: row, matching: raw))
      },
      date.map {
        FieldRead(field: .dateOfService, raw: $0, confidence: confidence(for: row, matching: $0), box: box(for: row, matching: $0))
      },
    ].compactMap { $0 }

    let fieldConfidences = reads.map(\.confidence)
    let lineConfidence: Confidence =
      fieldConfidences.contains(.low) ? .low : fieldConfidences.contains(.medium) ? .medium : .high

    drafts.append(
      LineDraft(
        lineNumber: lineNumber,
        dateOfService: date,
        code: code,
        descriptionFromBill: description(from: text, code: code?.value, amountRaw: reads.first(where: { $0.field == .billedCents })?.raw),
        units: 1,
        billedCents: amount,
        confidence: lineConfidence,
        provenance: Provenance(
          documentId: "",
          pageIndex: pageIndex,
          box: unionBox(row)
        ),
        reads: reads
      )
    )
    lineNumber += 1
  }

  return drafts
}

public func totalsFromTokens(_ tokens: [OcrToken]) -> Totals {
  let joined = tokens.map(\.text).joined(separator: " ")
  var totals = Totals()
  if let due = labeledAmount(in: joined, labels: ["amount due", "balance due", "you owe", "due"]) {
    totals.amountDueCents = due
    totals.patientResponsibilityCents = due
  }
  if let billed = labeledAmount(in: joined, labels: ["total charges", "total billed", "total"]) {
    totals.billedCents = billed
  } else if let sum = sumLineAmounts(tokens) {
    totals.billedCents = sum
  }
  return totals
}

public func episodeHintsFromTokens(_ tokens: [OcrToken]) -> Episode {
  var episode = Episode()
  let lines = groupRows(tokens).map { $0.map(\.text).joined(separator: " ") }
  for line in lines.prefix(12) {
    let lower = line.lowercased()
    if episode.providerName == nil, lower.contains("hospital") || lower.contains("medical") || lower.contains("clinic") {
      episode.providerName = line.trimmingCharacters(in: .whitespacesAndNewlines)
      episode.facilityName = episode.providerName
      if lower.contains("hospital") { episode.facilityKind = .hospital }
    }
    if episode.accountRef == nil, let account = capture(after: ["account", "acct", "account #", "acct #"], in: line) {
      episode.accountRef = account
    }
    if episode.serviceStart == nil, let date = firstDate(in: line) {
      episode.serviceStart = date
      episode.serviceEnd = date
    }
    if episode.zip == nil, let zip = firstZip(in: line) {
      episode.zip = zip
    }
  }
  return episode
}

private func groupRows(_ tokens: [OcrToken]) -> [[OcrToken]] {
  let sorted = tokens.sorted {
    if abs($0.box.y - $1.box.y) > 0.012 { return $0.box.y < $1.box.y }
    return $0.box.x < $1.box.x
  }
  var rows: [[OcrToken]] = []
  for token in sorted {
    if var last = rows.last, let anchor = last.first, abs(anchor.box.y - token.box.y) <= 0.018 {
      last.append(token)
      rows[rows.count - 1] = last.sorted { $0.box.x < $1.box.x }
    } else {
      rows.append([token])
    }
  }
  return rows
}

private func firstAmountCents(in text: String) -> Int? {
  let pattern = #"\$?\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})|[0-9]+\.[0-9]{2})"#
  guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
  let range = NSRange(text.startIndex..., in: text)
  let matches = regex.matches(in: text, range: range)
  guard let match = matches.last, let swiftRange = Range(match.range(at: 1), in: text) else { return nil }
  return amountCents(from: String(text[swiftRange]))
}

private func amountCents(from raw: String) -> Int? {
  let cleaned = raw.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
    .trimmingCharacters(in: .whitespaces)
  guard let value = Double(cleaned) else { return nil }
  return Int((value * 100).rounded())
}

private func firstCode(in text: String) -> CodeRef? {
  let pattern = #"\b([0-9]{5}|[A-Z][0-9]{4})\b"#
  guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
  let range = NSRange(text.startIndex..., in: text)
  guard let match = regex.firstMatch(in: text, range: range),
        let swiftRange = Range(match.range(at: 1), in: text)
  else { return nil }
  let value = String(text[swiftRange])
  if value.hasPrefix("9") || value.allSatisfy(\.isNumber) {
    return CodeRef(system: .CPT, value: value)
  }
  return CodeRef(system: .HCPCS, value: value)
}

private func firstDate(in text: String) -> String? {
  let patterns = [
    #"\b(20\d{2})-(\d{2})-(\d{2})\b"#,
    #"\b(\d{1,2})/(\d{1,2})/(20\d{2})\b"#,
  ]
  for pattern in patterns {
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    else { continue }
    if pattern.contains("-") {
      guard let y = Range(match.range(at: 1), in: text),
            let m = Range(match.range(at: 2), in: text),
            let d = Range(match.range(at: 3), in: text)
      else { continue }
      return "\(text[y])-\(text[m])-\(text[d])"
    } else {
      guard let m = Range(match.range(at: 1), in: text),
            let d = Range(match.range(at: 2), in: text),
            let y = Range(match.range(at: 3), in: text),
            let month = Int(text[m]), let day = Int(text[d])
      else { continue }
      return String(format: "%@-%02d-%02d", String(text[y]), month, day)
    }
  }
  return nil
}

private func firstZip(in text: String) -> String? {
  let pattern = #"\b(\d{5})(?:-\d{4})?\b"#
  guard let regex = try? NSRegularExpression(pattern: pattern),
        let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
        let range = Range(match.range(at: 1), in: text)
  else { return nil }
  return String(text[range])
}

private func labeledAmount(in text: String, labels: [String]) -> Int? {
  let lower = text.lowercased()
  for label in labels {
    guard let range = lower.range(of: label) else { continue }
    let after = String(text[range.upperBound...])
    if let cents = firstAmountCents(in: after) { return cents }
  }
  return nil
}

private func sumLineAmounts(_ tokens: [OcrToken]) -> Int? {
  let lines = linesFromTokens(tokens)
  let amounts = lines.compactMap(\.billedCents)
  guard !amounts.isEmpty else { return nil }
  return amounts.reduce(0, +)
}

private func capture(after labels: [String], in line: String) -> String? {
  let lower = line.lowercased()
  for label in labels {
    guard let range = lower.range(of: label) else { continue }
    var rest = String(line[range.upperBound...])
      .trimmingCharacters(in: CharacterSet(charactersIn: ":# ").union(.whitespaces))
    if let end = rest.firstIndex(where: { $0 == " " || $0 == "|" }) {
      rest = String(rest[..<end])
    }
    if !rest.isEmpty { return rest }
  }
  return nil
}

private func description(from text: String, code: String?, amountRaw: String?) -> String {
  var parts = text.split(whereSeparator: \.isWhitespace).map(String.init)
  if let code { parts.removeAll { $0 == code } }
  if let amountRaw {
    parts.removeAll { $0 == amountRaw || $0 == "$\(amountRaw)" || amountCents(from: $0) == amountCents(from: amountRaw) }
  }
  if let date = firstDate(in: text) {
    parts.removeAll { $0 == date || $0.replacingOccurrences(of: "/", with: "-") == date }
  }
  return parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func confidence(for row: [OcrToken], matching raw: String) -> Confidence {
  guard let token = row.first(where: { $0.text.contains(raw) || raw.contains($0.text) }) else {
    return .medium
  }
  if token.confidence >= 0.8 { return .high }
  if token.confidence >= 0.5 { return .medium }
  return .low
}

private func box(for row: [OcrToken], matching raw: String) -> NormalizedBox? {
  row.first(where: { $0.text.contains(raw) || raw.contains($0.text) })?.box ?? unionBox(row)
}

private func unionBox(_ row: [OcrToken]) -> NormalizedBox? {
  guard let first = row.first else { return nil }
  var minX = first.box.x
  var minY = first.box.y
  var maxX = first.box.x + first.box.width
  var maxY = first.box.y + first.box.height
  for token in row.dropFirst() {
    minX = min(minX, token.box.x)
    minY = min(minY, token.box.y)
    maxX = max(maxX, token.box.x + token.box.width)
    maxY = max(maxY, token.box.y + token.box.height)
  }
  return NormalizedBox(pageIndex: first.box.pageIndex, x: minX, y: minY, width: maxX - minX, height: maxY - minY)
}
