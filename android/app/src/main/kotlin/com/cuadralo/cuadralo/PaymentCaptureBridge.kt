package com.cuadralo.cuadralo

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import java.util.UUID

/**
 * Puente `MethodChannel` (`com.cuadralo/payment_capture`) y gestor de deep links
 * (`cuadralo://split`) entre Android y Flutter.
 *
 * Mantiene paridad completa con la implementación iOS para alimentar la Bandeja de
 * Pagos Detectados (48 h) y el modal de reparto en arranque en frío y en caliente.
 */
object PaymentCaptureBridge {
    const val CHANNEL_NAME = "com.cuadralo/payment_capture"

    private val mainHandler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var appContext: Context? = null
    private var activityRef: WeakReference<Activity>? = null
    private var queuedExpense: PendingDetectedExpense? = null
    private var isFlutterReady: Boolean = false

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        appContext = activity.applicationContext
        activityRef = WeakReference(activity)
        isFlutterReady = false

        val methodChannel = MethodChannel(messenger, CHANNEL_NAME)
        methodChannel.setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
        channel = methodChannel
    }

    fun detach(activity: Activity) {
        if (activityRef?.get() === activity) {
            activityRef = null
            channel?.setMethodCallHandler(null)
            channel = null
            isFlutterReady = false
        }
    }

    /**
     * Entrega un gasto detectado a Flutter o lo encola si el motor Dart aún no ha
     * consumido el evento inicial.
     */
    fun deliver(expense: PendingDetectedExpense) {
        mainHandler.post {
            val activeChannel = channel
            if (isFlutterReady && activeChannel != null) {
                activeChannel.invokeMethod("onDetectedExpenseOpened", expense.toMap())
            } else {
                queuedExpense = expense
            }
        }
    }

    /**
     * Procesa un `Intent` entrante con deep link `cuadralo://split?id=<uuid>` o
     * `cuadralo://split?merchant=...&amount=...`, o bien un extra con el ID del borrador.
     */
    fun handleIncomingIntent(context: Context, intent: Intent?): Boolean {
        if (intent == null) return false
        val applicationContext = context.applicationContext
        appContext = applicationContext

        val dataUri = intent.data
        if (dataUri != null && handleIncomingUri(applicationContext, dataUri)) {
            return true
        }

        val expenseId = intent.getStringExtra(DetectedExpenseNotificationManager.EXTRA_EXPENSE_ID)
            ?.trim()
            .orEmpty()
        if (expenseId.isNotEmpty()) {
            val stored = PendingExpenseStoreProvider.get(applicationContext).expense(expenseId)
            if (stored != null) {
                DetectedExpenseNotificationManager.cancelNotification(applicationContext, stored.id)
                deliver(stored)
                return true
            }
        }

        return false
    }

    fun handleIncomingUri(context: Context, uri: Uri): Boolean {
        if (!uri.scheme.equals("cuadralo", ignoreCase = true) ||
            !uri.host.equals("split", ignoreCase = true)
        ) {
            return false
        }

        val store = PendingExpenseStoreProvider.get(context.applicationContext)
        val id = uri.getQueryParameter("id")?.trim().orEmpty()
        if (id.isNotEmpty()) {
            val stored = store.expense(id)
            if (stored != null) {
                DetectedExpenseNotificationManager.cancelNotification(context.applicationContext, stored.id)
                deliver(stored)
                return true
            }
        }

        val rawAmount = uri.getQueryParameter("amount")
        val parsedAmount = rawAmount?.let { DetectedAmountParser.parse(it) }
        if (parsedAmount != null) {
            val rawMerchant = uri.getQueryParameter("merchant")?.trim().orEmpty()
            val safeMerchant = rawMerchant.ifEmpty { "Comercio desconocido" }
            val source = uri.getQueryParameter("source")?.trim()
                ?.takeIf { it.isNotEmpty() }
                ?: PendingDetectedExpense.SOURCE_ANDROID_NOTIFICATION

            val draft = PendingDetectedExpense(
                id = id.ifEmpty { UUID.randomUUID().toString() },
                merchant = safeMerchant,
                amount = parsedAmount.amount,
                currencyCode = parsedAmount.currencyCode,
                source = source,
            )
            val persisted = store.save(draft)
            deliver(persisted)
            return true
        }

        return false
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("NO_CONTEXT", "Contexto Android no disponible", null)
            return
        }

        val store = PendingExpenseStoreProvider.get(context)

        when (call.method) {
            "consumeInitialDetectedExpense" -> {
                isFlutterReady = true
                val pending = queuedExpense
                queuedExpense = null
                result.success(pending?.toMap())
            }

            "getPendingExpenses" -> {
                val list = store.allExpenses().map { it.toMap() }
                result.success(list)
            }

            "clearPendingExpense" -> {
                val id = when (val args = call.arguments) {
                    is Map<*, *> -> args["id"] as? String
                    is String -> args
                    else -> null
                }?.trim().orEmpty()

                if (id.isNotEmpty()) {
                    store.remove(id)
                    DetectedExpenseNotificationManager.cancelNotification(context, id)
                }
                result.success(null)
            }

            "clearAllPendingExpenses" -> {
                val ids = store.allExpenses().map { it.id }
                store.removeAll()
                DetectedExpenseNotificationManager.cancelNotifications(context, ids)
                result.success(null)
            }

            "isNotificationListenerEnabled" -> {
                result.success(
                    PaymentNotificationListenerService.isNotificationListenerEnabled(context),
                )
            }

            "openNotificationListenerSettings" -> {
                val launcherContext = activityRef?.get() ?: context
                result.success(
                    PaymentNotificationListenerService.openNotificationListenerSettings(
                        launcherContext,
                    ),
                )
            }

            "openShortcutsApp" -> {
                result.success(false)
            }

            else -> result.notImplemented()
        }
    }
}
