package com.cuadralo.cuadralo

import java.util.Locale

/**
 * Resultado del parseo de una notificación de pago de Google Wallet o una app bancaria.
 */
data class ParsedPaymentNotification(
    val merchant: String,
    val amount: Double,
    val currencyCode: String = "EUR",
)

/**
 * Parser puro de notificaciones de pago para Android (Google Wallet y bancos habituales
 * en España). Extrae importe (soportando formato español `14,50 €` y punto decimal `14.50`)
 * y comercio mediante expresiones regulares, descartando notificaciones ajenas a pagos.
 */
object PaymentNotificationParser {
    const val GOOGLE_WALLET_PACKAGE = "com.google.android.apps.walletnfcrel"
    const val GOOGLE_PAY_LEGACY_PACKAGE = "com.google.android.apps.nbu.paisa.user"

    private const val FALLBACK_MERCHANT = "Comercio desconocido"

    val SUPPORTED_PACKAGES: Set<String> = setOf(
        GOOGLE_WALLET_PACKAGE,
        GOOGLE_PAY_LEGACY_PACKAGE,
        // BBVA
        "com.bbva.bbvacontigo",
        "com.bbva.nxt_es",
        // Santander
        "es.bancosantander.apps",
        "com.santander.app",
        // CaixaBank / Imagin
        "es.lacaixa.mobile.android.newwapicon",
        "com.imaginbank.app",
        // Revolut
        "com.revolut.revolut",
        // ING
        "www.ingdirect.nativeframe",
        // Banco Sabadell
        "net.inverline.bancosabadell.officelocator.android",
        // Bankinter
        "com.bankinter.launcher",
        // Openbank
        "es.openbank.mobile",
        // N26
        "de.number26.android",
        // Abanca
        "com.abanca.banca",
        // Unicaja
        "es.univia.unicajamovil",
        // Ibercaja
        "es.ibercaja.ibercajaapp",
        // Kutxabank
        "com.kutxabank.android",
        // EVO Banco
        "es.evobanco.bancamovil",
        // Trade Republic / Wise / Curve
        "com.traderepublic.app",
        "com.transferwise.android",
        "com.imaginecurve.curve.prd",
    )

    private val WALLET_PACKAGES: Set<String> = setOf(
        GOOGLE_WALLET_PACKAGE,
        GOOGLE_PAY_LEGACY_PACKAGE,
    )

    private val IGNORED_KEYWORDS: List<String> = listOf(
        "has recibido",
        "te ha enviado",
        "te envió",
        "bizum recibido",
        "ingreso en cuenta",
        "abono en cuenta",
        "nómina",
        "nomina",
        "devolución",
        "devolucion",
        "reembolso",
        "refund",
        "received",
        "sent you",
        "código de verificación",
        "codigo de verificacion",
        "clave de confirmación",
        "clave de confirmacion",
        "código de seguridad",
        "codigo de seguridad",
        "autoriza la operación",
        "autoriza esta operación",
        "confirma tu compra",
        "otp",
        "rechazado",
        "rechazada",
        "denegado",
        "denegada",
        "declined",
        "saldo insuficiente",
        "insufficient funds",
        "promoción",
        "promocion",
        "cashback",
        "actualiza tu app",
    )

    private val PAYMENT_KEYWORDS: List<String> = listOf(
        "pago",
        "pagado",
        "compra",
        "cargo",
        "gasto",
        "tarjeta",
        "paid",
        "spent",
        "payment",
        "purchase",
        "charged",
        "visa",
        "mastercard",
        "contactless",
        "google pay",
        "google wallet",
    )

    private val GENERIC_TITLES: Set<String> = setOf(
        "google wallet",
        "google pay",
        "wallet",
        "bbva",
        "santander",
        "banco santander",
        "caixabank",
        "imagin",
        "revolut",
        "ing",
        "banco sabadell",
        "sabadell",
        "bankinter",
        "openbank",
        "n26",
        "abanca",
        "unicaja",
        "ibercaja",
        "kutxabank",
        "evo banco",
        "trade republic",
        "wise",
        "curve",
        "pago realizado",
        "pago con tarjeta",
        "compra con tarjeta",
        "compra realizada",
        "nuevo movimiento",
        "cargo en tarjeta",
        "alerta de compra",
        "notificación de compra",
        "notificacion de compra",
        "card payment",
        "payment",
        "purchase",
        "gasto detectado",
    )

    // Importes con símbolo o código de divisa detrás: "14,50 €", "1.234,56 €", "14.50 EUR", "19€"
    private val AMOUNT_SUFFIX_CURRENCY_REGEX = Regex(
        """(?<![+\-\d])(\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)\s*(€|EUR|USD|\$|GBP|£)(?![A-Za-z])""",
        RegexOption.IGNORE_CASE,
    )

    // Importes con símbolo o código de divisa delante: "€14.50", "EUR 14,50", "$25.00", "£9.99"
    private val AMOUNT_PREFIX_CURRENCY_REGEX = Regex(
        """(?<![+\-A-Za-z])(€|EUR|USD|\$|GBP|£)\s*(\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?!\d)""",
        RegexOption.IGNORE_CASE,
    )

    // Importe decimal sin símbolo de divisa cuando hay contexto de pago (ej. "Pago de 14.50 en Mercadona")
    private val PLAIN_DECIMAL_AMOUNT_REGEX = Regex(
        """(?<![+\-\d:*•/])(\d{1,6}[.,]\d{2})(?![\d:/])""",
    )

    // Signo "+" delante de importe (indica abono/ingreso)
    private val POSITIVE_CREDIT_REGEX = Regex(
        """\+\s*(?:€|EUR|USD|\$|GBP|£)?\s*\d+(?:[.,]\d{1,2})?""",
        RegexOption.IGNORE_CASE,
    )

    // Comercio explícito: "en Mercadona", "at Starbucks", "comercio: Lidl"
    private val MERCHANT_EXPLICIT_PATTERNS: List<Regex> = listOf(
        Regex("""(?:comercio|establecimiento)\s*[:\-]\s*([^\n.,;|•]+)""", RegexOption.IGNORE_CASE),
        Regex("""\ben\s+([^\n.,;|•]+)""", RegexOption.IGNORE_CASE),
        Regex("""\bat\s+([^\n.,;|•]+)""", RegexOption.IGNORE_CASE),
    )

    // Cláusulas finales que suelen aparecer tras el nombre del comercio en notificaciones bancarias
    private val TRAILING_CLAUSE_REGEX = Regex(
        """\s+(?:con\s+(?:tu\s+)?(?:tarjeta|visa|mastercard|apple|google|débito|debito|crédito|credito|\*|•)|por\s+(?:importe\s+de\s+)?\d|el\s+\d{1,2}[/\-]|mediante\s+|autorizad[oa]|with\s+(?:your\s+)?(?:card|visa|mastercard|google|\*|•)|using\s+|for\s+[€$£\d]|on\s+\d{1,2}[/\-]).*$""",
        RegexOption.IGNORE_CASE,
    )

    private val CARD_MASK_SUFFIX_REGEX = Regex("""\s*(?:[•*]{2,}\s*\d{2,4}|\(\s*\d{4}\s*\)).*$""")

    private val NON_MERCHANT_PHRASES: Set<String> = setOf(
        "tu tarjeta",
        "tarjeta",
        "tu cuenta",
        "cuenta",
        "cuenta nómina",
        "cuenta nomina",
        "efectivo",
        "cajero",
        "comercio",
        "españa",
        "espana",
    )

    private val NON_MERCHANT_PREFIXES: List<String> = listOf(
        "tu tarjeta",
        "tarjeta ",
        "tu cuenta",
        "cuenta ",
        "efectivo ",
        "cajero ",
    )

    fun isSupportedPackage(packageName: String): Boolean =
        SUPPORTED_PACKAGES.contains(packageName.trim())

    fun parse(
        packageName: String,
        title: String?,
        text: String?,
        bigText: String? = null,
        subText: String? = null,
    ): ParsedPaymentNotification? {
        val normalizedPackage = packageName.trim()
        if (!isSupportedPackage(normalizedPackage)) return null

        val cleanTitle = normalizeWhitespace(title)
        val bodySource = normalizeWhitespace(bigText).ifEmpty { normalizeWhitespace(text) }
        val secondaryBody = normalizeWhitespace(text)
        val cleanSubText = normalizeWhitespace(subText)

        val combinedParts = listOf(cleanTitle, bodySource, secondaryBody, cleanSubText)
            .filter { it.isNotEmpty() }
            .distinct()
        if (combinedParts.isEmpty()) return null

        val combinedText = combinedParts.joinToString(" · ")
        val lowerCombined = combinedText.lowercase(Locale.ROOT)

        if (POSITIVE_CREDIT_REGEX.containsMatchIn(combinedText)) return null
        if (IGNORED_KEYWORDS.any { lowerCombined.contains(it) }) return null

        val isWalletApp = WALLET_PACKAGES.contains(normalizedPackage)
        val hasPaymentKeyword = PAYMENT_KEYWORDS.any { lowerCombined.contains(it) }

        val parsedAmount = extractAmount(
            primary = bodySource,
            fallback = combinedText,
            allowPlainDecimal = isWalletApp || hasPaymentKeyword,
        ) ?: return null

        // Si no es Google Wallet y no contiene ninguna palabra de pago ni patrón claro de comercio,
        // evitamos falsos positivos de notificaciones informativas con cifras (p. ej. saldo).
        val merchantFromText = extractMerchantFromBody(bodySource)
            ?: extractMerchantFromBody(secondaryBody)
            ?: extractMerchantFromBody(cleanTitle)

        if (!isWalletApp && !hasPaymentKeyword && merchantFromText == null) {
            return null
        }

        val merchant = merchantFromText
            ?: extractMerchantFromTitle(cleanTitle)
            ?: extractMerchantFromLeadingSegment(bodySource)
            ?: FALLBACK_MERCHANT

        return ParsedPaymentNotification(
            merchant = merchant,
            amount = parsedAmount.amount,
            currencyCode = parsedAmount.currencyCode,
        )
    }

    private fun extractAmount(
        primary: String,
        fallback: String,
        allowPlainDecimal: Boolean,
    ): DetectedAmountParser.ParsedAmount? {
        for (candidate in listOf(primary, fallback).filter { it.isNotEmpty() }.distinct()) {
            AMOUNT_SUFFIX_CURRENCY_REGEX.find(candidate)?.let { match ->
                val raw = "${match.groupValues[1]} ${match.groupValues[2]}"
                DetectedAmountParser.parse(raw)?.let { return it }
            }
            AMOUNT_PREFIX_CURRENCY_REGEX.find(candidate)?.let { match ->
                val raw = "${match.groupValues[1]}${match.groupValues[2]}"
                DetectedAmountParser.parse(raw)?.let { return it }
            }
        }

        if (allowPlainDecimal) {
            for (candidate in listOf(primary, fallback).filter { it.isNotEmpty() }.distinct()) {
                PLAIN_DECIMAL_AMOUNT_REGEX.find(candidate)?.let { match ->
                    DetectedAmountParser.parse(match.groupValues[1])?.let { return it }
                }
            }
        }

        return null
    }

    private fun extractMerchantFromBody(source: String): String? {
        if (source.isEmpty()) return null
        for (pattern in MERCHANT_EXPLICIT_PATTERNS) {
            for (match in pattern.findAll(source)) {
                val cleaned = cleanMerchantCandidate(match.groupValues[1])
                if (cleaned != null) return cleaned
            }
        }
        return null
    }

    private fun extractMerchantFromTitle(title: String): String? {
        if (title.isEmpty()) return null
        val lower = title.lowercase(Locale.ROOT)
        if (GENERIC_TITLES.contains(lower)) return null
        if (GENERIC_TITLES.any { lower.startsWith("$it ") || lower.startsWith("$it:") }) {
            // Permite casos como "Google Wallet · Mercadona" si extraemos tras separador.
            val split = title.split("·", "•", "|", " - ", ":").map { it.trim() }
            if (split.size >= 2) {
                for (segment in split.drop(1)) {
                    val cleaned = cleanMerchantCandidate(segment)
                    if (cleaned != null) return cleaned
                }
            }
            return null
        }

        // Si el título ya contiene un importe (p. ej. "Pago de 14,50 €"), no es el nombre del comercio.
        if (AMOUNT_SUFFIX_CURRENCY_REGEX.containsMatchIn(title) ||
            AMOUNT_PREFIX_CURRENCY_REGEX.containsMatchIn(title) ||
            PLAIN_DECIMAL_AMOUNT_REGEX.containsMatchIn(title)
        ) {
            return null
        }

        return cleanMerchantCandidate(title)
    }

    private fun extractMerchantFromLeadingSegment(body: String): String? {
        if (body.isEmpty()) return null
        val segments = body.split("·", "•", "|", "\n")
            .map { it.trim() }
            .filter { it.isNotEmpty() }
        if (segments.size < 2) return null

        for (segment in segments) {
            if (AMOUNT_SUFFIX_CURRENCY_REGEX.containsMatchIn(segment) ||
                AMOUNT_PREFIX_CURRENCY_REGEX.containsMatchIn(segment) ||
                PLAIN_DECIMAL_AMOUNT_REGEX.containsMatchIn(segment)
            ) {
                continue
            }
            val cleaned = cleanMerchantCandidate(segment)
            if (cleaned != null) return cleaned
        }
        return null
    }

    private fun cleanMerchantCandidate(raw: String): String? {
        var cleaned = normalizeWhitespace(raw)
        if (cleaned.isEmpty()) return null

        cleaned = TRAILING_CLAUSE_REGEX.replace(cleaned, "")
        cleaned = CARD_MASK_SUFFIX_REGEX.replace(cleaned, "")
        cleaned = cleaned.trim(' ', '.', ',', ';', ':', '-', '·', '•', '"', '\'', '«', '»')
        cleaned = normalizeWhitespace(cleaned)

        if (cleaned.length < 2) return null
        val lower = cleaned.lowercase(Locale.ROOT)
        if (NON_MERCHANT_PHRASES.contains(lower)) return null
        if (NON_MERCHANT_PREFIXES.any { lower.startsWith(it) }) return null
        if (GENERIC_TITLES.contains(lower)) return null
        if (cleaned.all { it.isDigit() || it == ',' || it == '.' || it == '€' || it == '$' || it == '£' }) {
            return null
        }

        return if (cleaned.length > 80) cleaned.substring(0, 80).trim() else cleaned
    }

    private fun normalizeWhitespace(input: String?): String =
        input?.replace(Regex("""\s+"""), " ")?.trim().orEmpty()
}
