package com.cuadralo.cuadralo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Procesa las acciones en segundo plano sobre la notificación local de gasto detectado
 * (pulsar "Ignorar" o descartar explícitamente la notificación).
 */
class DetectedExpenseNotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != DetectedExpenseNotificationManager.ACTION_IGNORE_EXPENSE &&
            action != DetectedExpenseNotificationManager.ACTION_DISMISS_EXPENSE
        ) {
            return
        }

        val expenseId = intent.getStringExtra(DetectedExpenseNotificationManager.EXTRA_EXPENSE_ID)
            ?.trim()
            .orEmpty()
        if (expenseId.isEmpty()) return

        PendingExpenseStoreProvider.get(context).remove(expenseId)
        DetectedExpenseNotificationManager.cancelNotification(context, expenseId)
    }
}
