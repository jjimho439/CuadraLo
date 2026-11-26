import Foundation

/// Borrador temporal de un pago detectado antes de que el usuario confirme
/// si desea registrarlo como gasto compartido en SQLite.
struct PendingDetectedExpense: Codable, Equatable {
  let id: String
  let merchant: String
  let amount: Double
  let currencyCode: String
  let source: String
  let detectedAt: String

  init(
    id: String = UUID().uuidString,
    merchant: String,
    amount: Double,
    currencyCode: String = "EUR",
    source: String = "apple_pay",
    detectedAt: Date = Date()
  ) {
    self.id = id
    self.merchant = merchant
    self.amount = amount
    self.currencyCode = currencyCode
    self.source = source
    self.detectedAt = Self.iso8601Formatter.string(from: detectedAt)
  }

  var detectedAtDate: Date? {
    Self.iso8601Formatter.date(from: detectedAt)
      ?? Self.fallbackIso8601Formatter.date(from: detectedAt)
  }

  var deepLinkURL: URL? {
    var components = URLComponents()
    components.scheme = "cuadralo"
    components.host = "split"
    components.queryItems = [
      URLQueryItem(name: "id", value: id)
    ]
    return components.url
  }

  func toDictionary() -> [String: Any] {
    [
      "id": id,
      "merchant": merchant,
      "amount": amount,
      "currencyCode": currencyCode,
      "source": source,
      "detectedAt": detectedAt,
    ]
  }

  private static let iso8601Formatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()

  private static let fallbackIso8601Formatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
  }()
}

/// Parsea importes enviados por Apple Atajos en formatos localizados
/// (p. ej. "14,50 €", "1.234,56 €", "14.50", "$25.00").
enum DetectedAmountParser {
  struct ParsedAmount: Equatable {
    let amount: Double
    let currencyCode: String
  }

  static func parse(_ rawValue: String) -> ParsedAmount? {
    let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    // Rechaza explícitamente valores negativos.
    if trimmed.contains("-") {
      return nil
    }

    let currencyCode = detectCurrencyCode(in: trimmed)

    let filtered = trimmed.filter { $0.isNumber || $0 == "," || $0 == "." }
    guard !filtered.isEmpty else { return nil }

    let normalized = normalizeDecimalSeparators(
      filtered,
      hasEuroHint: currencyCode == "EUR" && (trimmed.contains("€") || trimmed.uppercased().contains("EUR"))
    )

    guard let value = Double(normalized), value.isFinite, value > 0 else {
      return nil
    }

    let rounded = (value * 100).rounded() / 100
    return ParsedAmount(amount: rounded, currencyCode: currencyCode)
  }

  private static func detectCurrencyCode(in text: String) -> String {
    let upper = text.uppercased()
    if text.contains("€") || upper.contains("EUR") {
      return "EUR"
    }
    if text.contains("$") || upper.contains("USD") {
      return "USD"
    }
    if text.contains("£") || upper.contains("GBP") {
      return "GBP"
    }
    return "EUR"
  }

  private static func normalizeDecimalSeparators(_ numeric: String, hasEuroHint: Bool) -> String {
    let hasComma = numeric.contains(",")
    let hasDot = numeric.contains(".")

    if hasComma && hasDot {
      // El último separador indica decimales; el otro actúa como separador de miles.
      let lastComma = numeric.lastIndex(of: ",")!
      let lastDot = numeric.lastIndex(of: ".")!
      if lastComma > lastDot {
        return numeric.replacingOccurrences(of: ".", with: "")
          .replacingOccurrences(of: ",", with: ".")
      } else {
        return numeric.replacingOccurrences(of: ",", with: "")
      }
    }

    if hasComma {
      let parts = numeric.split(separator: ",", omittingEmptySubsequences: false)
      if parts.count == 2 && parts[1].count <= 2 {
        return numeric.replacingOccurrences(of: ",", with: ".")
      }
      return numeric.replacingOccurrences(of: ",", with: "")
    }

    if hasDot {
      let parts = numeric.split(separator: ".", omittingEmptySubsequences: false)
      if parts.count > 2 {
        return numeric.replacingOccurrences(of: ".", with: "")
      }
      if parts.count == 2 && parts[1].count == 3 && parts[0] != "0" && hasEuroHint {
        return numeric.replacingOccurrences(of: ".", with: "")
      }
    }

    return numeric
  }
}

/// Almacén temporal basado en UserDefaults para gastos detectados pendientes de decisión.
///
/// No escribe en SQLite: los registros ignorados o caducados se eliminan sin contaminar
/// el dashboard de gastos compartidos.
final class PendingExpenseStore {
  static let shared = PendingExpenseStore()

  private static let storageKey = "com.cuadralo.pending_detected_expenses"
  private let userDefaults: UserDefaults
  private let expirationInterval: TimeInterval
  private let queue = DispatchQueue(label: "com.cuadralo.pending_expense_store")

  init(
    userDefaults: UserDefaults = .standard,
    expirationInterval: TimeInterval = 48 * 60 * 60
  ) {
    self.userDefaults = userDefaults
    self.expirationInterval = expirationInterval
  }

  func save(_ expense: PendingDetectedExpense, now: Date = Date()) {
    queue.sync {
      var items = loadUnexpiredLocked(now: now)
      items.removeAll { $0.id == expense.id }
      items.append(expense)
      persistLocked(items)
    }
  }

  func expense(withId id: String, now: Date = Date()) -> PendingDetectedExpense? {
    queue.sync {
      let items = loadUnexpiredLocked(now: now)
      return items.first { $0.id == id }
    }
  }

  func allExpenses(now: Date = Date()) -> [PendingDetectedExpense] {
    queue.sync {
      loadUnexpiredLocked(now: now)
    }
  }

  func remove(id: String, now: Date = Date()) {
    queue.sync {
      var items = loadUnexpiredLocked(now: now)
      items.removeAll { $0.id == id }
      persistLocked(items)
    }
  }

  func removeAll() {
    queue.sync {
      userDefaults.removeObject(forKey: Self.storageKey)
    }
  }

  private func loadUnexpiredLocked(now: Date) -> [PendingDetectedExpense] {
    guard let data = userDefaults.data(forKey: Self.storageKey) else {
      return []
    }
    guard let decoded = try? JSONDecoder().decode([PendingDetectedExpense].self, from: data) else {
      userDefaults.removeObject(forKey: Self.storageKey)
      return []
    }

    let valid = decoded.filter { item in
      guard let date = item.detectedAtDate else { return true }
      return now.timeIntervalSince(date) <= expirationInterval
    }

    if valid.count != decoded.count {
      persistLocked(valid)
    }

    return valid
  }

  private func persistLocked(_ items: [PendingDetectedExpense]) {
    if items.isEmpty {
      userDefaults.removeObject(forKey: Self.storageKey)
      return
    }
    if let data = try? JSONEncoder().encode(items) {
      userDefaults.set(data, forKey: Self.storageKey)
    }
  }
}
