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

  @Test func deduplicatesRetriedPaymentsWithinThreeMinutesByMerchantOrExactAmount() {
    let suiteName = "com.cuadralo.tests.dedup.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = PendingExpenseStore(userDefaults: defaults)
    let t0 = Date(timeIntervalSince1970: 1_764_500_000)

    let initial = PendingDetectedExpense(
      id: "draft-original",
      merchant: "Mercadona",
      amount: 14.50,
      currencyCode: "EUR",
      source: "apple_pay",
      detectedAt: t0
    )
    let savedInitial = store.save(initial, now: t0)
    #expect(savedInitial.id == "draft-original")

    // Reintento a los 90s con el mismo comercio (espacios y mayúsculas distintos):
    // debe reutilizar el id original y renovar detectedAt.
    let t1 = t0.addingTimeInterval(90)
    let retrySameMerchant = PendingDetectedExpense(
      id: "draft-retry-merchant",
      merchant: "  MERCADONA  ",
      amount: 15.20,
      currencyCode: "EUR",
      source: "apple_pay",
      detectedAt: t1
    )
    let mergedMerchant = store.save(retrySameMerchant, now: t1)
    #expect(mergedMerchant.id == "draft-original")
    #expect(mergedMerchant.merchant == "MERCADONA")
    #expect(mergedMerchant.amount == 15.20)
    #expect(mergedMerchant.detectedAtDate == t1)
    #expect(store.allExpenses(now: t1).count == 1)

    // Reintento a los 120s de t1 con otro texto de comercio pero el mismo importe exacto:
    // debe sobrescribir el mismo borrador manteniendo id y renovando detectedAt.
    let t2 = t1.addingTimeInterval(120)
    let retrySameAmount = PendingDetectedExpense(
      id: "draft-retry-amount",
      merchant: "Supermercado Centro",
      amount: 15.20,
      currencyCode: "EUR",
      source: "apple_pay",
      detectedAt: t2
    )
    let mergedAmount = store.save(retrySameAmount, now: t2)
    #expect(mergedAmount.id == "draft-original")
    #expect(mergedAmount.merchant == "Supermercado Centro")
    #expect(mergedAmount.detectedAtDate == t2)
    #expect(store.allExpenses(now: t2).count == 1)

    // Pasados más de 3 minutos desde t2, debe crearse un borrador nuevo y ordenarse primero.
    let t3 = t2.addingTimeInterval(181)
    let laterExpense = PendingDetectedExpense(
      id: "draft-later",
      merchant: "Supermercado Centro",
      amount: 15.20,
      currencyCode: "EUR",
      source: "apple_pay",
      detectedAt: t3
    )
    let savedLater = store.save(laterExpense, now: t3)
    #expect(savedLater.id == "draft-later")

    let all = store.allExpenses(now: t3)
    #expect(all.map(\.id) == ["draft-later", "draft-original"])
  }

  @Test func notificationRequestUsesDraftIdAsIdentifier() {
    let expense = PendingDetectedExpense(
      id: "draft-notif-1",
      merchant: "Cafetería Sol",
      amount: 6.50,
      currencyCode: "EUR",
      source: "apple_pay"
    )

    let request = DetectedExpenseNotificationManager.shared.makeNotificationRequest(for: expense)
    #expect(request.identifier == "draft-notif-1")
    #expect(
      request.content.userInfo[DetectedExpenseNotificationManager.pendingExpenseIdUserInfoKey]
        as? String == "draft-notif-1"
    )
  }
}
