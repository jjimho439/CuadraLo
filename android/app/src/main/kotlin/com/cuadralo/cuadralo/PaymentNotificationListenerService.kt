package com.cuadralo.cuadralo

import android.app.Activity
import android.app.Notification
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationManagerCompat

/**
 * Servicio nativo Android (`NotificationListenerService`) que captura en segundo plano
 * notificaciones de Google Wallet y apps bancarias españolas, aplica deduplicación
 * inteligente de 3 minutos con retención de 48 h y lanza la notificación interactiva
 * de CuadraLo.
 */
class PaymentNotificationListenerService : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val statusBarNotification = sbn ?: return
        val sourcePackage = statusBarNotification.packageName ?: return

        // Ignorar notificaciones propias de CuadraLo para evitar bucles.
        if (sourcePackage == packageName) return
        if (!PaymentNotificationParser.isSupportedPackage(sourcePackage)) return

        val notification = statusBarNotification.notification ?: return
        val flags = notification.flags
        if ((flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        if ((flags and Notification.FLAG_ONGOING_EVENT) != 0) return

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()

        val parsed = PaymentNotificationParser.parse(
            packageName = sourcePackage,
            title = title,
            text = text,
            bigText = bigText,
            subText = subText,
        ) ?: return

        val draft = PendingDetectedExpense(
            merchant = parsed.merchant,
            amount = parsed.amount,
            currencyCode = parsed.currencyCode,
            source = PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION,
        )

        val persisted = PendingExpenseStoreProvider.get(applicationContext).save(draft)
        DetectedExpenseNotificationManager.showNotification(applicationContext, persisted)
    }

    companion object {
        /**
         * Comprueba si CuadraLo tiene concedido el permiso de **Acceso a notificaciones**.
         */
        fun isNotificationListenerEnabled(context: Context): Boolean {
            val enabledPackages = NotificationManagerCompat.getEnabledListenerPackages(context)
            if (enabledPackages.contains(context.packageName)) {
                return true
            }

            val flatListeners = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners",
            ) ?: return false

            val expectedComponent = ComponentName(
                context,
                PaymentNotificationListenerService::class.java,
            ).flattenToString()

            return flatListeners.split(':').any { entry ->
                entry.equals(expectedComponent, ignoreCase = true) ||
                    entry.contains(context.packageName, ignoreCase = true)
            }
        }

        /**
         * Abre de forma segura los ajustes del sistema de **Acceso a notificaciones**.
         */
        fun openNotificationListenerSettings(context: Context): Boolean {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                if (context !is Activity) {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            }
            return try {
                context.startActivity(intent)
                true
            } catch (_: ActivityNotFoundException) {
                false
            } catch (_: SecurityException) {
                false
            }
        }
    }
}
