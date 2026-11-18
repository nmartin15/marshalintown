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
    let amount = chargeAmount(in: row)
    let code = firstCode(in: text, row: row)
    let date = firstDate(in: text)
    guard amount != nil || code != nil else { continue }
    // Totals / due rows feed Totals, not charge lines.
    if code == nil {
      let lower = text.lowercased()
      if lower.contains("due") || lower.contains("balance") || lower.contains("total") || lower.contains("owe")
        || lower.contains("payment") || lower.contains("insurance") || lower.contains("adjustment")
      {
        continue
      }
    }

    let amountRaw = amount.map { cents in
      row.compactMap { token -> (token: OcrToken, cents: Int)? in
        guard let value = amountCents(from: token.text), value == cents else { return nil }
        return (token, value)
      }
      .max(by: { $0.token.box.x < $1.token.box.x })?
      .token.text ?? String(cents)
    }

    let reads: [FieldRead] = [
      code.map {
        FieldRead(field: .code, raw: $0.value, confidence: confidence(for: row, matching: $0.value), box: box(for: row, matching: $0.value))
      },
      amount.map { cents in
        let raw = amountRaw ?? String(cents)
        var conf = confidence(for: row, matching: raw)
        // Money on the left half of a page is often a quantity or wrong column.
        if let token = row.first(where: { amountCents(from: $0.text) == cents }), token.box.x < 0.45 {
          conf = weaker(conf, .low)
        }
        return FieldRead(field: .billedCents, raw: raw, confidence: conf, box: box(for: row, matching: raw))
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
        descriptionFromBill: description(from: text, code: code?.value, amountRaw: amountRaw, date: date),
        units: units(from: row, excludingAmount: amount),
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
  if let due = labeledAmount(in: joined, labels: ["amount due", "balance due", "you owe", "patient balance", "due"]) {
    totals.amountDueCents = due
    totals.patientResponsibilityCents = due
  }
  if let billed = labeledAmount(in: joined, labels: ["total charges", "total billed", "account balance", "total"]) {
    totals.billedCents = billed
  } else if let sum = sumLineAmounts(tokens) {
    totals.billedCents = sum
  }
  return totals
}

public func episodeHintsFromTokens(_ tokens: [OcrToken]) -> Episode {
  var episode = Episode()
  let lines = groupRows(tokens).map { $0.map(\.text).joined(separator: " ") }
  for line in lines.prefix(16) {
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

/// Guess document kind from printed labels (and optional charge lines) when the patient did not pick one.
public func documentKindHint(from tokens: [OcrToken], lineDrafts: [LineDraft] = []) -> DocumentKind? {
  let lower = tokens.map(\.text).joined(separator: " ").lowercased()
  if lower.contains("explanation of benefits") || lower.contains("this is not a bill") {
    return .eob
  }
  if lower.contains("good faith estimate") {
    return .goodFaithEstimate
  }
  if lower.contains("denied") || lower.contains("denial") {
    return .denial
  }

  let codedLines = lineDrafts.filter { $0.code != nil }.count
  if codedLines >= 2 || lower.contains("itemized") || (lower.contains("cpt") && lower.contains("charge")) {
    return .itemizedBill
  }
  if codedLines == 1, !(lower.contains("amount due") || lower.contains("please pay") || lower.contains("balance due")) {
    return .itemizedBill
  }
  if lower.contains("amount due") || lower.contains("please pay") || lower.contains("balance due")
    || lower.contains("account summary") || lower.contains("patient statement")
  {
    return .summaryBill
  }
  if codedLines == 0, lower.contains("total charges") || lower.contains("amount you owe") {
    return .summaryBill
  }
  return nil
}

private func groupRows(_ tokens: [OcrToken]) -> [[OcrToken]] {
  let heights = tokens.map(\.box.height).sorted()
  let medianHeight = heights.isEmpty ? 0.03 : heights[heights.count / 2]
  let yTolerance = max(0.012, min(0.028, medianHeight * 0.85))

  let sorted = tokens.sorted {
    if abs($0.box.y - $1.box.y) > yTolerance * 0.65 { return $0.box.y < $1.box.y }
    return $0.box.x < $1.box.x
  }
  var rows: [[OcrToken]] = []
  for token in sorted {
    if var last = rows.last, let anchor = last.first, abs(anchor.box.y - token.box.y) <= yTolerance {
      last.append(token)
      rows[rows.count - 1] = last.sorted { $0.box.x < $1.box.x }
    } else {
      rows.append([token])
    }
  }
  return rows
}

/// Prefer the rightmost money token on the row (charge column).
private func chargeAmount(in row: [OcrToken]) -> Int? {
  let moneyTokens = row.compactMap { token -> (OcrToken, Int)? in
    guard let cents = amountCents(from: token.text), looksLikeMoney(token.text) else { return nil }
    return (token, cents)
  }
  if let rightmost = moneyTokens.max(by: { $0.0.box.x < $1.0.box.x }) {
    return rightmost.1
  }
  let text = row.map(\.text).joined(separator: " ")
  return firstAmountCents(in: text)
}

private func looksLikeMoney(_ raw: String) -> Bool {
  let cleaned = raw.trimmingCharacters(in: .whitespaces)
  if cleaned.contains(".") || cleaned.contains(",") || cleaned.contains("$") { return true }
  // Bare integers are usually units or codes, not dollars.
  return false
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

private func firstCode(in text: String, row: [OcrToken]) -> CodeRef? {
  let pattern = #"\b([0-9]{5}|[A-Z][0-9]{4})\b"#
  guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
  let range = NSRange(text.startIndex..., in: text)
  let matches = regex.matches(in: text, range: range)
  for match in matches {
    guard let swiftRange = Range(match.range(at: 1), in: text) else { continue }
    let value = String(text[swiftRange])
    if isLikelyZip(value, in: row) { continue }
    if value.hasPrefix("9") || value.allSatisfy(\.isNumber) {
      return CodeRef(system: .CPT, value: value)
    }
    return CodeRef(system: .HCPCS, value: value)
  }
  return nil
}

private func isLikelyZip(_ value: String, in row: [OcrToken]) -> Bool {
  guard value.count == 5, value.allSatisfy(\.isNumber) else { return false }
  let joined = row.map(\.text).joined(separator: " ").lowercased()
  if joined.contains("zip") || joined.contains("postal") { return true }
  // Without a money token, a lone 5-digit number is usually a ZIP or account fragment.
  if !row.contains(where: { looksLikeMoney($0.text) }) { return true }
  return false
}

private func firstDate(in text: String) -> String? {
  if let match = matchGroups(in: text, pattern: #"\b(20\d{2})-(\d{2})-(\d{2})\b"#) {
    return "\(match[0])-\(match[1])-\(match[2])"
  }
  for pattern in [#"\b(\d{1,2})/(\d{1,2})/(20\d{2})\b"#, #"\b(\d{1,2})-(\d{1,2})-(20\d{2})\b"#, #"\b(\d{1,2})\.(\d{1,2})\.(20\d{2})\b"#] {
    guard let match = matchGroups(in: text, pattern: pattern),
          let month = Int(match[0]), let day = Int(match[1])
    else { continue }
    return String(format: "%@-%02d-%02d", match[2], month, day)
  }
  return nil
}

private func matchGroups(in text: String, pattern: String) -> [String]? {
  guard let regex = try? NSRegularExpression(pattern: pattern),
        let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
  else { return nil }
  var parts: [String] = []
  for index in 1 ..< match.numberOfRanges {
    guard let range = Range(match.range(at: index), in: text) else { return nil }
    parts.append(String(text[range]))
  }
  return parts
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

private func description(from text: String, code: String?, amountRaw: String?, date: String?) -> String {
  var parts = text.split(whereSeparator: \.isWhitespace).map(String.init)
  if let code { parts.removeAll { $0 == code } }
  if let amountRaw {
    parts.removeAll { $0 == amountRaw || $0 == "$\(amountRaw)" || amountCents(from: $0) == amountCents(from: amountRaw) }
  }
  if let date {
    parts.removeAll {
      $0 == date
        || $0.replacingOccurrences(of: "/", with: "-") == date
        || $0.replacingOccurrences(of: ".", with: "-") == date
    }
  }
  return parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func units(from row: [OcrToken], excludingAmount: Int?) -> Double? {
  for token in row {
    let text = token.text.trimmingCharacters(in: .whitespaces)
    guard text.allSatisfy(\.isNumber), text.count <= 3, let value = Double(text), value > 0, value < 100 else { continue }
    if let excludingAmount, amountCents(from: text) == excludingAmount { continue }
    if looksLikeMoney(text) { continue }
    // Prefer small integers left of the money column.
    if let money = row.first(where: { looksLikeMoney($0.text) }), token.box.x < money.box.x {
      return value
    }
  }
  return 1
}

private func confidence(for row: [OcrToken], matching raw: String) -> Confidence {
  guard let token = row.first(where: { $0.text.contains(raw) || raw.contains($0.text) }) else {
    return .medium
  }
  if token.confidence >= 0.8 { return .high }
  if token.confidence >= 0.5 { return .medium }
  return .low
}

private func weaker(_ left: Confidence, _ right: Confidence) -> Confidence {
  let rank: [Confidence: Int] = [.high: 2, .medium: 1, .low: 0]
  return (rank[left] ?? 0) <= (rank[right] ?? 0) ? left : right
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
