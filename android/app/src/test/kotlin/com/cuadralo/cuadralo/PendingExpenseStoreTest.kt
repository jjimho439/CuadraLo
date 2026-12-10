package com.cuadralo.cuadralo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private class InMemoryPendingExpenseStorage : PendingExpenseStorage {
    private var items: List<PendingDetectedExpense> = emptyList()

    override fun loadAll(): List<PendingDetectedExpense> = items.toList()

    override fun saveAll(items: List<PendingDetectedExpense>) {
        this.items = items.toList()
    }

    override fun clear() {
        items = emptyList()
    }
}

class PendingExpenseStoreTest {
    @Test
    fun savesRetrievesExpiresAfter48HoursAndRemoves() {
        val storage = InMemoryPendingExpenseStorage()
        val store = PendingExpenseStore(storage = storage)
        val t0 = 1_764_500_000_000L

        val expense = PendingDetectedExpense(
            id = "exp-android-1",
            merchant = "Mercadona",
            amount = 18.40,
            currencyCode = "EUR",
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
            detectedAt = PendingDetectedExpense.formatIso8601(t0),
        )

        store.save(expense, nowMillis = t0)
        assertEquals(expense, store.expense("exp-android-1", nowMillis = t0))

        // Vigente a las 47 h 59 min
        val almost48h = t0 + (48L * 60L * 60L * 1000L) - 60_000L
        assertNotNull(store.expense("exp-android-1", nowMillis = almost48h))

        // Caducado pasadas las 48 h
        val after48h = t0 + (48L * 60L * 60L * 1000L) + 1_000L
        assertNull(store.expense("exp-android-1", nowMillis = after48h))
        assertTrue(store.allExpenses(nowMillis = after48h).isEmpty())

        store.save(expense, nowMillis = t0)
        store.remove("exp-android-1", nowMillis = t0)
        assertTrue(store.allExpenses(nowMillis = t0).isEmpty())
    }

    @Test
    fun deduplicatesRetriedPaymentsWithinThreeMinutesByMerchantOrExactAmount() {
        val storage = InMemoryPendingExpenseStorage()
        val store = PendingExpenseStore(storage = storage)
        val t0 = 1_764_500_000_000L

        val initial = PendingDetectedExpense(
            id = "draft-original",
            merchant = "Mercadona",
            amount = 14.50,
            currencyCode = "EUR",
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
            detectedAt = PendingDetectedExpense.formatIso8601(t0),
        )
        val savedInitial = store.save(initial, nowMillis = t0)
        assertEquals("draft-original", savedInitial.id)

        // Reintento a los 90 s con mismo comercio (espacios y mayúsculas distintos):
        // reutiliza id original y renueva detectedAt.
        val t1 = t0 + 90_000L
        val retrySameMerchant = PendingDetectedExpense(
            id = "draft-retry-merchant",
            merchant = "  MERCADONA  ",
            amount = 15.20,
            currencyCode = "EUR",
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
            detectedAt = PendingDetectedExpense.formatIso8601(t1),
        )
        val mergedMerchant = store.save(retrySameMerchant, nowMillis = t1)
        assertEquals("draft-original", mergedMerchant.id)
        assertEquals("MERCADONA", mergedMerchant.merchant)
        assertEquals(15.20, mergedMerchant.amount, 0.001)
        assertEquals(t1, mergedMerchant.detectedAtMillis)
        assertEquals(1, store.allExpenses(nowMillis = t1).size)

        // Reintento a los 120 s de t1 (p. ej. notificación del banco tras Google Wallet)
        // con otro texto de comercio pero el mismo importe exacto: sobrescribe manteniendo id.
        val t2 = t1 + 120_000L
        val retrySameAmount = PendingDetectedExpense(
            id = "draft-retry-amount",
            merchant = "Supermercado Centro",
            amount = 15.20,
            currencyCode = "EUR",
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
            detectedAt = PendingDetectedExpense.formatIso8601(t2),
        )
        val mergedAmount = store.save(retrySameAmount, nowMillis = t2)
        assertEquals("draft-original", mergedAmount.id)
        assertEquals("Supermercado Centro", mergedAmount.merchant)
        assertEquals(t2, mergedAmount.detectedAtMillis)
        assertEquals(1, store.allExpenses(nowMillis = t2).size)

        // Pasados más de 3 minutos desde t2 (181 s), se crea un borrador nuevo ordenado primero.
        val t3 = t2 + 181_000L
        val laterExpense = PendingDetectedExpense(
            id = "draft-later",
            merchant = "Supermercado Centro",
            amount = 15.20,
            currencyCode = "EUR",
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
            detectedAt = PendingDetectedExpense.formatIso8601(t3),
        )
        val savedLater = store.save(laterExpense, nowMillis = t3)
        assertEquals("draft-later", savedLater.id)

        val all = store.allExpenses(nowMillis = t3)
        assertEquals(listOf("draft-later", "draft-original"), all.map { it.id })
    }

    @Test
    fun buildsDeepLinkAndMapWithIosParity() {
        val expense = PendingDetectedExpense(
            id = "uuid-android-42",
            merchant = "Cafetería Sol",
            amount = 6.50,
            currencyCode = "EUR",
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
            detectedAt = "2026-12-10T18:00:00.000Z",
        )

        assertEquals("cuadralo://split?id=uuid-android-42", expense.deepLinkUriString)
        val map = expense.toMap()
        assertEquals("uuid-android-42", map["id"])
        assertEquals("Cafetería Sol", map["merchant"])
        assertEquals(6.50, map["amount"])
        assertEquals("EUR", map["currencyCode"])
        assertEquals("android_notification", map["source"])
        assertEquals("2026-12-10T18:00:00.000Z", map["detectedAt"])
    }
}
