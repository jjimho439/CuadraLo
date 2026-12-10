package com.cuadralo.cuadralo

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

/**
 * Gestiona el canal y el envío de notificaciones locales interactivas de CuadraLo
 * cuando el sensor nativo Android detecta un pago en segundo plano.
 */
object DetectedExpenseNotificationManager {
    const val CHANNEL_ID = "cuadralo_detected_expenses"
    const val CHANNEL_NAME = "Pagos detectados"
    const val CHANNEL_DESCRIPTION =
        "Avisos interactivos para dividir pagos detectados automáticamente"

    const val ACTION_IGNORE_EXPENSE = "com.cuadralo.cuadralo.ACTION_IGNORE_EXPENSE"
    const val ACTION_DISMISS_EXPENSE = "com.cuadralo.cuadralo.ACTION_DISMISS_EXPENSE"
    const val EXTRA_EXPENSE_ID = "cuadralo_pending_expense_id"

    private const val NOTIFICATION_ID = 41001

    /**
     * Crea o asegura el canal de notificaciones de alta importancia en Android 8+.
     */
    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = CHANNEL_DESCRIPTION
        }
        manager.createNotificationChannel(channel)
    }

    /**
     * Muestra o actualiza la notificación local interactiva asociada a un borrador.
     *
     * Usa `expense.id` como `tag` de la notificación para sobrescribir la notificación
     * anterior en caso de reintento dentro de la ventana de deduplicación de 3 minutos.
     */
    @SuppressLint("MissingPermission")
    fun showNotification(context: Context, expense: PendingDetectedExpense) {
        if (!canPostNotifications(context)) return

        ensureChannel(context)

        val formattedAmount = formatAmount(expense.amount, expense.currencyCode)
        val body =
            "Se ha detectado un gasto de $formattedAmount en ${expense.merchant}. " +
                "¿Deseas registrarlo como pago compartido?"

        val requestCodeBase = expense.id.hashCode()

        val splitIntent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse(expense.deepLinkUriString),
            context,
            MainActivity::class.java,
        ).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_EXPENSE_ID, expense.id)
        }

        val splitPendingIntent = PendingIntent.getActivity(
            context,
            requestCodeBase,
            splitIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val ignoreIntent = Intent(context, DetectedExpenseNotificationActionReceiver::class.java).apply {
            action = ACTION_IGNORE_EXPENSE
            putExtra(EXTRA_EXPENSE_ID, expense.id)
        }
        val ignorePendingIntent = PendingIntent.getBroadcast(
            context,
            requestCodeBase + 1,
            ignoreIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val dismissIntent = Intent(context, DetectedExpenseNotificationActionReceiver::class.java).apply {
            action = ACTION_DISMISS_EXPENSE
            putExtra(EXTRA_EXPENSE_ID, expense.id)
        }
        val dismissPendingIntent = PendingIntent.getBroadcast(
            context,
            requestCodeBase + 2,
            dismissIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Gasto detectado")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setAutoCancel(true)
            .setContentIntent(splitPendingIntent)
            .setDeleteIntent(dismissPendingIntent)
            .addAction(0, "Dividir gasto", splitPendingIntent)
            .addAction(0, "Ignorar", ignorePendingIntent)
            .build()

        NotificationManagerCompat.from(context).notify(expense.id, NOTIFICATION_ID, notification)
    }

    /**
     * Cancela la notificación asociada a un borrador concreto.
     */
    fun cancelNotification(context: Context, expenseId: String) {
        if (expenseId.isBlank()) return
        NotificationManagerCompat.from(context).cancel(expenseId, NOTIFICATION_ID)
    }

    /**
     * Cancela todas las notificaciones asociadas a la lista de borradores proporcionada.
     */
    fun cancelNotifications(context: Context, expenseIds: Collection<String>) {
        if (expenseIds.isEmpty()) return
        val manager = NotificationManagerCompat.from(context)
        for (expenseId in expenseIds) {
            if (expenseId.isNotBlank()) {
                manager.cancel(expenseId, NOTIFICATION_ID)
            }
        }
    }

    fun canPostNotifications(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return false
        }
        return NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    fun formatAmount(amount: Double, currencyCode: String): String {
        val spanishLocale = Locale.Builder().setLanguage("es").setRegion("ES").build()
        return try {
            val formatter = NumberFormat.getCurrencyInstance(spanishLocale).apply {
                currency = Currency.getInstance(currencyCode.uppercase(Locale.ROOT))
                minimumFractionDigits = 2
                maximumFractionDigits = 2
            }
            formatter.format(amount)
        } catch (_: Exception) {
            val fallback = String.format(Locale.US, "%.2f", amount).replace('.', ',')
            val symbol = when (currencyCode.uppercase(Locale.ROOT)) {
                "EUR" -> "€"
                "USD" -> "$"
                "GBP" -> "£"
                else -> currencyCode.uppercase(Locale.ROOT)
            }
            "$fallback $symbol"
        }
    }
}
