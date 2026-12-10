package com.cuadralo.cuadralo

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.ParseException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import kotlin.math.abs
import kotlin.math.round

/**
 * Borrador temporal de un pago detectado antes de que el usuario confirme
 * si desea registrarlo como gasto compartido en SQLite.
 */
data class PendingDetectedExpense(
    val id: String = UUID.randomUUID().toString(),
    val merchant: String,
    val amount: Double,
    val currencyCode: String = "EUR",
    val source: String = SOURCE_ANDROID_NOTIFICATION,
    val detectedAt: String = formatIso8601(System.currentTimeMillis()),
) {
    val detectedAtMillis: Long?
        get() = parseIso8601(detectedAt)

    val deepLinkUriString: String
        get() = "cuadralo://split?id=$id"

    fun toMap(): Map<String, Any> = mapOf(
        "id" to id,
        "merchant" to merchant,
        "amount" to amount,
        "currencyCode" to currencyCode,
        "source" to source,
        "detectedAt" to detectedAt,
    )

    companion object {
        const val SOURCE_ANDROID_NOTIFICATION = "android_notification"
        const val SOURCE_APPLE_PAY = "apple_pay"

        private val utcTimeZone: TimeZone = TimeZone.getTimeZone("UTC")

        fun formatIso8601(epochMillis: Long): String {
            val formatter = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
                timeZone = utcTimeZone
            }
            return formatter.format(Date(epochMillis))
        }

        fun parseIso8601(raw: String): Long? {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) return null
            val patterns = arrayOf(
                "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
                "yyyy-MM-dd'T'HH:mm:ss'Z'",
                "yyyy-MM-dd'T'HH:mm:ss.SSSXXX",
                "yyyy-MM-dd'T'HH:mm:ssXXX",
            )
            for (pattern in patterns) {
                try {
                    val formatter = SimpleDateFormat(pattern, Locale.US).apply {
                        timeZone = utcTimeZone
                        isLenient = false
                    }
                    val parsed = formatter.parse(trimmed)
                    if (parsed != null) return parsed.time
                } catch (_: ParseException) {
                    // Probar siguiente formato ISO-8601.
                } catch (_: IllegalArgumentException) {
                    // Patrón XXX no soportado en versiones antiguas.
                }
            }
            return null
        }
    }
}

/**
 * Parsea importes en formatos localizados (p. ej. "14,50 €", "1.234,56 €", "14.50", "$25.00").
 */
object DetectedAmountParser {
    data class ParsedAmount(
        val amount: Double,
        val currencyCode: String,
    )

    fun parse(rawValue: String): ParsedAmount? {
        val trimmed = rawValue.trim()
        if (trimmed.isEmpty()) return null
        if (trimmed.contains('-')) return null

        val currencyCode = detectCurrencyCode(trimmed)
        val filtered = trimmed.filter { it.isDigit() || it == ',' || it == '.' }
        if (filtered.isEmpty()) return null

        val upper = trimmed.uppercase(Locale.ROOT)
        val hasEuroHint = currencyCode == "EUR" && (trimmed.contains('€') || upper.contains("EUR"))
        val normalized = normalizeDecimalSeparators(filtered, hasEuroHint = hasEuroHint)

        val value = normalized.toDoubleOrNull() ?: return null
        if (!value.isFinite() || value <= 0.0) return null

        val rounded = round(value * 100.0) / 100.0
        return ParsedAmount(amount = rounded, currencyCode = currencyCode)
    }

    private fun detectCurrencyCode(text: String): String {
        val upper = text.uppercase(Locale.ROOT)
        return when {
            text.contains('€') || upper.contains("EUR") -> "EUR"
            text.contains('$') || upper.contains("USD") -> "USD"
            text.contains('£') || upper.contains("GBP") -> "GBP"
            else -> "EUR"
        }
    }

    private fun normalizeDecimalSeparators(numeric: String, hasEuroHint: Boolean): String {
        val hasComma = numeric.contains(',')
        val hasDot = numeric.contains('.')

        if (hasComma && hasDot) {
            val lastComma = numeric.lastIndexOf(',')
            val lastDot = numeric.lastIndexOf('.')
            return if (lastComma > lastDot) {
                numeric.replace(".", "").replace(',', '.')
            } else {
                numeric.replace(",", "")
            }
        }

        if (hasComma) {
            val parts = numeric.split(',')
            return if (parts.size == 2 && parts[1].length <= 2) {
                numeric.replace(',', '.')
            } else {
                numeric.replace(",", "")
            }
        }

        if (hasDot) {
            val parts = numeric.split('.')
            if (parts.size > 2) {
                return numeric.replace(".", "")
            }
            if (parts.size == 2 && parts[1].length == 3 && parts[0] != "0" && hasEuroHint) {
                return numeric.replace(".", "")
            }
        }

        return numeric
    }
}

/**
 * Abstracción de persistencia temporal para facilitar pruebas unitarias JVM sin Android SDK.
 */
interface PendingExpenseStorage {
    fun loadAll(): List<PendingDetectedExpense>
    fun saveAll(items: List<PendingDetectedExpense>)
    fun clear()
}

/**
 * Persistencia temporal basada en SharedPreferences (sin escribir en SQLite).
 */
class SharedPreferencesPendingExpenseStorage(
    context: Context,
) : PendingExpenseStorage {
    private val preferences = context.applicationContext.getSharedPreferences(
        PREFS_NAME,
        Context.MODE_PRIVATE,
    )

    override fun loadAll(): List<PendingDetectedExpense> {
        val rawJson = preferences.getString(STORAGE_KEY, null) ?: return emptyList()
        return try {
            val array = JSONArray(rawJson)
            buildList {
                for (index in 0 until array.length()) {
                    val obj = array.optJSONObject(index) ?: continue
                    val id = obj.optString("id", "").trim()
                    val merchant = obj.optString("merchant", "").trim()
                    val amount = obj.optDouble("amount", Double.NaN)
                    if (id.isEmpty() || !amount.isFinite() || amount <= 0.0) continue

                    val currencyCode = obj.optString("currencyCode", "EUR").ifBlank { "EUR" }
                    val source = obj.optString("source", PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION)
                        .ifBlank { PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION }
                    val detectedAt = obj.optString("detectedAt", "")
                        .ifBlank { PendingDetectedExpense.formatIso8601(System.currentTimeMillis()) }

                    add(
                        PendingDetectedExpense(
                            id = id,
                            merchant = merchant.ifEmpty { "Comercio desconocido" },
                            amount = amount,
                            currencyCode = currencyCode,
                            source = source,
                            detectedAt = detectedAt,
                        ),
                    )
                }
            }
        } catch (_: Exception) {
            preferences.edit().remove(STORAGE_KEY).apply()
            emptyList()
        }
    }

    override fun saveAll(items: List<PendingDetectedExpense>) {
        if (items.isEmpty()) {
            clear()
            return
        }
        val array = JSONArray()
        for (item in items) {
            val obj = JSONObject().apply {
                put("id", item.id)
                put("merchant", item.merchant)
                put("amount", item.amount)
                put("currencyCode", item.currencyCode)
                put("source", item.source)
                put("detectedAt", item.detectedAt)
            }
            array.put(obj)
        }
        preferences.edit().putString(STORAGE_KEY, array.toString()).apply()
    }

    override fun clear() {
        preferences.edit().remove(STORAGE_KEY).apply()
    }

    companion object {
        private const val PREFS_NAME = "com.cuadralo.payment_capture_prefs"
        private const val STORAGE_KEY = "com.cuadralo.pending_detected_expenses"
    }
}

/**
 * Almacén temporal para gastos detectados pendientes de decisión (retención 48 h)
 * con ventana de deduplicación inteligente de 3 minutos.
 */
class PendingExpenseStore(
    private val storage: PendingExpenseStorage,
    private val expirationMillis: Long = DEFAULT_EXPIRATION_MILLIS,
    private val deduplicationWindowMillis: Long = DEFAULT_DEDUPLICATION_WINDOW_MILLIS,
) {
    private val lock = Any()

    /**
     * Guarda un borrador detectado aplicando deduplicación inteligente de 3 minutos.
     *
     * Si existe otro borrador activo en los últimos `deduplicationWindowMillis` ms con
     * el mismo comercio (case-insensitive y trimmed) o el mismo importe exacto y divisa,
     * actualiza ese borrador conservando su `id` y renovando `detectedAt`.
     */
    fun save(
        expense: PendingDetectedExpense,
        nowMillis: Long = System.currentTimeMillis(),
    ): PendingDetectedExpense = synchronized(lock) {
        val items = loadUnexpiredLocked(nowMillis).toMutableList()

        val sameIdIndex = items.indexOfFirst { it.id == expense.id }
        if (sameIdIndex >= 0) {
            items[sameIdIndex] = expense
            persistLocked(items)
            return expense
        }

        val duplicateIndex = findRecentDuplicateIndex(expense, items, nowMillis)
        if (duplicateIndex != null) {
            val existing = items[duplicateIndex]
            val trimmedMerchant = expense.merchant.trim()
            val merged = PendingDetectedExpense(
                id = existing.id,
                merchant = trimmedMerchant.ifEmpty { existing.merchant },
                amount = expense.amount,
                currencyCode = expense.currencyCode,
                source = expense.source,
                detectedAt = PendingDetectedExpense.formatIso8601(nowMillis),
            )
            items[duplicateIndex] = merged
            persistLocked(items)
            return merged
        }

        items.add(expense)
        persistLocked(items)
        expense
    }

    fun expense(
        id: String,
        nowMillis: Long = System.currentTimeMillis(),
    ): PendingDetectedExpense? = synchronized(lock) {
        loadUnexpiredLocked(nowMillis).firstOrNull { it.id == id }
    }

    /**
     * Devuelve los borradores vigentes ordenados del más reciente al más antiguo.
     */
    fun allExpenses(
        nowMillis: Long = System.currentTimeMillis(),
    ): List<PendingDetectedExpense> = synchronized(lock) {
        loadUnexpiredLocked(nowMillis).sortedByDescending { it.detectedAtMillis ?: Long.MIN_VALUE }
    }

    fun remove(
        id: String,
        nowMillis: Long = System.currentTimeMillis(),
    ) = synchronized(lock) {
        val items = loadUnexpiredLocked(nowMillis).filterNot { it.id == id }
        persistLocked(items)
    }

    fun removeAll() = synchronized(lock) {
        storage.clear()
    }

    private fun loadUnexpiredLocked(nowMillis: Long): List<PendingDetectedExpense> {
        val decoded = storage.loadAll()
        if (decoded.isEmpty()) return emptyList()

        val valid = decoded.filter { item ->
            val detectedMillis = item.detectedAtMillis ?: return@filter true
            (nowMillis - detectedMillis) <= expirationMillis
        }

        if (valid.size != decoded.size) {
            persistLocked(valid)
        }

        return valid
    }

    private fun findRecentDuplicateIndex(
        incoming: PendingDetectedExpense,
        items: List<PendingDetectedExpense>,
        nowMillis: Long,
    ): Int? {
        val incomingMerchant = normalizeMerchant(incoming.merchant)

        var bestIndex: Int? = null
        var bestMillis = Long.MIN_VALUE

        items.forEachIndexed { index, existing ->
            val existingMillis = existing.detectedAtMillis ?: return@forEachIndexed
            val elapsed = nowMillis - existingMillis
            if (elapsed < 0 || elapsed > deduplicationWindowMillis) return@forEachIndexed

            val existingMerchant = normalizeMerchant(existing.merchant)
            val sameMerchant = incomingMerchant.isNotEmpty() && existingMerchant == incomingMerchant
            val sameExactAmount =
                amountsMatchExactly(existing.amount, incoming.amount) &&
                    existing.currencyCode.equals(incoming.currencyCode, ignoreCase = true)

            if ((sameMerchant || sameExactAmount) && existingMillis >= bestMillis) {
                bestMillis = existingMillis
                bestIndex = index
            }
        }

        return bestIndex
    }

    private fun persistLocked(items: List<PendingDetectedExpense>) {
        if (items.isEmpty()) {
            storage.clear()
        } else {
            storage.saveAll(items)
        }
    }

    companion object {
        const val DEFAULT_EXPIRATION_MILLIS: Long = 48L * 60L * 60L * 1000L
        const val DEFAULT_DEDUPLICATION_WINDOW_MILLIS: Long = 3L * 60L * 1000L

        private fun normalizeMerchant(merchant: String): String =
            merchant.trim().lowercase(Locale.ROOT)

        private fun amountsMatchExactly(lhs: Double, rhs: Double): Boolean =
            abs(lhs - rhs) < 0.000001
    }
}

/**
 * Proveedor singleton del almacén temporal para compartir estado entre el servicio
 * en segundo plano, el BroadcastReceiver y la actividad principal.
 */
object PendingExpenseStoreProvider {
    @Volatile
    private var instance: PendingExpenseStore? = null

    fun get(context: Context): PendingExpenseStore {
        return instance ?: synchronized(this) {
            instance ?: PendingExpenseStore(
                storage = SharedPreferencesPendingExpenseStorage(context.applicationContext),
            ).also { instance = it }
        }
    }
}
