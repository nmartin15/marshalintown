import Foundation

public func formatCents(_ cents: Int) -> String {
  let sign = cents < 0 ? "-" : ""
  let absolute = abs(cents)
  let dollars = absolute / 100
  let remainder = absolute % 100
  let formatter = NumberFormatter()
  formatter.numberStyle = .decimal
  formatter.groupingSeparator = ","
  formatter.maximumFractionDigits = 0
  let dollarText = formatter.string(from: NSNumber(value: dollars)) ?? String(dollars)
  return "\(sign)$\(dollarText).\(String(format: "%02d", remainder))"
}

public func addDays(_ isoDate: String, _ days: Int) -> String {
  let parts = isoDate.prefix(10).split(separator: "-").compactMap { Int($0) }
  guard parts.count == 3 else { return String(isoDate.prefix(10)) }
  var components = DateComponents()
  components.year = parts[0]
  components.month = parts[1]
  components.day = parts[2]
  let calendar = Calendar(identifier: .gregorian)
  guard let date = calendar.date(from: components),
        let next = calendar.date(byAdding: .day, value: days, to: date)
  else {
    return String(isoDate.prefix(10))
  }
  let formatter = DateFormatter()
  formatter.calendar = calendar
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = TimeZone(secondsFromGMT: 0)
  formatter.dateFormat = "yyyy-MM-dd"
  return formatter.string(from: next)
}

public func daysBetween(_ start: String, _ end: String) -> Int {
  let formatter = DateFormatter()
  formatter.calendar = Calendar(identifier: .gregorian)
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = TimeZone(secondsFromGMT: 0)
  formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
  let from = formatter.date(from: "\(start.prefix(10))T00:00:00Z") ?? Date()
  let to = formatter.date(from: "\(end.prefix(10))T00:00:00Z") ?? Date()
  return Int(round(to.timeIntervalSince(from) / 86_400))
}
