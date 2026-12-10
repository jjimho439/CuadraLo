package com.cuadralo.cuadralo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PaymentNotificationParserTest {
    @Test
    fun parsesGoogleWalletSpanishNotification() {
        val parsed = PaymentNotificationParser.parse(
            packageName = PaymentNotificationParser.GOOGLE_WALLET_PACKAGE,
            title = "Mercadona",
            text = "14,50 € con Visa •••• 4321",
        )

        assertNotNull(parsed)
        assertEquals("Mercadona", parsed!!.merchant)
        assertEquals(14.50, parsed.amount, 0.001)
        assertEquals("EUR", parsed.currencyCode)
    }

    @Test
    fun parsesGoogleWalletDotDecimalAndThousandsAmount() {
        val parsed = PaymentNotificationParser.parse(
            packageName = PaymentNotificationParser.GOOGLE_WALLET_PACKAGE,
            title = "MediaMarkt",
            text = "1.234,56 € con Mastercard •••• 9988",
        )

        assertNotNull(parsed)
        assertEquals("MediaMarkt", parsed!!.merchant)
        assertEquals(1234.56, parsed.amount, 0.001)
        assertEquals("EUR", parsed.currencyCode)

        val dotDecimal = PaymentNotificationParser.parse(
            packageName = PaymentNotificationParser.GOOGLE_WALLET_PACKAGE,
            title = "Starbucks",
            text = "14.50 EUR with Visa",
        )
        assertNotNull(dotDecimal)
        assertEquals("Starbucks", dotDecimal!!.merchant)
        assertEquals(14.50, dotDecimal.amount, 0.001)
        assertEquals("EUR", dotDecimal.currencyCode)
    }

    @Test
    fun parsesSpanishBankNotifications() {
        val bbva = PaymentNotificationParser.parse(
            packageName = "com.bbva.bbvacontigo",
            title = "BBVA",
            text = "Compra con tarjeta de 23,40 € en ZARA HOME con tarjeta *1234",
        )
        assertNotNull(bbva)
        assertEquals("ZARA HOME", bbva!!.merchant)
        assertEquals(23.40, bbva.amount, 0.001)
        assertEquals("EUR", bbva.currencyCode)

        val santander = PaymentNotificationParser.parse(
            packageName = "es.bancosantander.apps",
            title = "Pago con tarjeta",
            text = "Has realizado un pago de 18.90 € en Restaurante El Puerto el 10/12.",
        )
        assertNotNull(santander)
        assertEquals("Restaurante El Puerto", santander!!.merchant)
        assertEquals(18.90, santander.amount, 0.001)

        val caixabank = PaymentNotificationParser.parse(
            packageName = "es.lacaixa.mobile.android.newwapicon",
            title = "CaixaBank",
            text = "Cargo en tarjeta de 45,00 € en Gasolinera Repsol",
        )
        assertNotNull(caixabank)
        assertEquals("Gasolinera Repsol", caixabank!!.merchant)
        assertEquals(45.00, caixabank.amount, 0.001)

        val ing = PaymentNotificationParser.parse(
            packageName = "www.ingdirect.nativeframe",
            title = "ING",
            text = "Pago de 9,80 EUR en Cafetería Sol con tu tarjeta de débito",
        )
        assertNotNull(ing)
        assertEquals("Cafetería Sol", ing!!.merchant)
        assertEquals(9.80, ing.amount, 0.001)
    }

    @Test
    fun parsesRevolutAndForeignCurrencies() {
        val revolutEur = PaymentNotificationParser.parse(
            packageName = "com.revolut.revolut",
            title = "Revolut",
            text = "You spent €12.75 at Uber Eats",
        )
        assertNotNull(revolutEur)
        assertEquals("Uber Eats", revolutEur!!.merchant)
        assertEquals(12.75, revolutEur.amount, 0.001)
        assertEquals("EUR", revolutEur.currencyCode)

        val revolutUsd = PaymentNotificationParser.parse(
            packageName = "com.revolut.revolut",
            title = "Revolut",
            text = "Paid $25.00 at Coffee Lab with Visa",
        )
        assertNotNull(revolutUsd)
        assertEquals("Coffee Lab", revolutUsd!!.merchant)
        assertEquals(25.00, revolutUsd.amount, 0.001)
        assertEquals("USD", revolutUsd.currencyCode)
    }

    @Test
    fun parsesPlainDecimalAmountWhenPaymentKeywordPresent() {
        val parsed = PaymentNotificationParser.parse(
            packageName = "com.bbva.bbvacontigo",
            title = "Pago realizado",
            text = "Pago de 14.50 en Panadería Central",
        )
        assertNotNull(parsed)
        assertEquals("Panadería Central", parsed!!.merchant)
        assertEquals(14.50, parsed.amount, 0.001)
        assertEquals("EUR", parsed.currencyCode)
    }

    @Test
    fun ignoresUnsupportedPackagesAndNonExpenseNotifications() {
        assertFalse(PaymentNotificationParser.isSupportedPackage("com.whatsapp"))
        assertTrue(
            PaymentNotificationParser.isSupportedPackage(
                PaymentNotificationParser.GOOGLE_WALLET_PACKAGE,
            ),
        )

        assertNull(
            PaymentNotificationParser.parse(
                packageName = "com.whatsapp",
                title = "Ana",
                text = "Te debo 14,50 € en Mercadona",
            ),
        )

        // Bizum recibido / abono / ingreso
        assertNull(
            PaymentNotificationParser.parse(
                packageName = "com.bbva.bbvacontigo",
                title = "BBVA",
                text = "Has recibido un Bizum de 15,00 € de Ana López",
            ),
        )

        // Importe con signo + (abono)
        assertNull(
            PaymentNotificationParser.parse(
                packageName = "com.revolut.revolut",
                title = "Revolut",
                text = "+14,50 € de Carlos",
            ),
        )

        // Código OTP / verificación
        assertNull(
            PaymentNotificationParser.parse(
                packageName = "es.bancosantander.apps",
                title = "Santander",
                text = "Tu código de verificación es 482910 para tu compra de 19,90 €",
            ),
        )

        // Reembolso / devolución
        assertNull(
            PaymentNotificationParser.parse(
                packageName = "com.revolut.revolut",
                title = "Revolut",
                text = "Refund of €19.99 from Amazon",
            ),
        )

        // Pago rechazado
        assertNull(
            PaymentNotificationParser.parse(
                packageName = "es.lacaixa.mobile.android.newwapicon",
                title = "CaixaBank",
                text = "Pago rechazado de 32,00 € en Mercadona por saldo insuficiente",
            ),
        )
    }

    @Test
    fun parsesDetectedAmountsAcrossLocalizedFormats() {
        val commaEuro = DetectedAmountParser.parse("14,50 €")
        assertNotNull(commaEuro)
        assertEquals(14.50, commaEuro!!.amount, 0.001)
        assertEquals("EUR", commaEuro.currencyCode)

        val dotPlain = DetectedAmountParser.parse("14.50")
        assertNotNull(dotPlain)
        assertEquals(14.50, dotPlain!!.amount, 0.001)
        assertEquals("EUR", dotPlain.currencyCode)

        val thousands = DetectedAmountParser.parse("1.234,56 €")
        assertNotNull(thousands)
        assertEquals(1234.56, thousands!!.amount, 0.001)

        assertNull(DetectedAmountParser.parse("-5,00 €"))
        assertNull(DetectedAmountParser.parse("0,00 €"))
        assertNull(DetectedAmountParser.parse("sin importe"))
    }
}
