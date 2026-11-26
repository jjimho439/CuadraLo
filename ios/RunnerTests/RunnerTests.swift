import Foundation
import Testing

@testable import Runner

struct RunnerTests {
  @Test func parsesLocalizedAmounts() {
    let euroComma = DetectedAmountParser.parse("14,50 €")
    #expect(euroComma?.amount == 14.50)
    #expect(euroComma?.currencyCode == "EUR")

    let euroThousands = DetectedAmountParser.parse("1.234,56 €")
    #expect(euroThousands?.amount == 1234.56)
    #expect(euroThousands?.currencyCode == "EUR")

    let plainDot = DetectedAmountParser.parse("19.99")
    #expect(plainDot?.amount == 19.99)
    #expect(plainDot?.currencyCode == "EUR")

    let usd = DetectedAmountParser.parse("$25.00")
    #expect(usd?.amount == 25.00)
    #expect(usd?.currencyCode == "USD")

    #expect(DetectedAmountParser.parse("-5,00 €") == nil)
    #expect(DetectedAmountParser.parse("0,00 €") == nil)
    #expect(DetectedAmountParser.parse("sin importe") == nil)
  }

  @Test func pendingExpenseStoreSavesRetrievesAndRemoves() {
    let suiteName = "com.cuadralo.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = PendingExpenseStore(userDefaults: defaults, expirationInterval: 3600)
    let now = Date()
    let expense = PendingDetectedExpense(
      id: "exp-1",
      merchant: "Mercadona",
      amount: 18.40,
      currencyCode: "EUR",
      source: "apple_pay",
      detectedAt: now
    )

    store.save(expense, now: now)
    #expect(store.expense(withId: "exp-1", now: now) == expense)
    #expect(store.expense(withId: "exp-1", now: now.addingTimeInterval(4000)) == nil)

    store.save(expense, now: now)
    store.remove(id: "exp-1", now: now)
    #expect(store.allExpenses(now: now).isEmpty)
  }
}
