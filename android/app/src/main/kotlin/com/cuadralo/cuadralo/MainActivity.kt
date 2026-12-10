package com.cuadralo.cuadralo

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DetectedExpenseNotificationManager.ensureChannel(this)
        PaymentCaptureBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        PaymentCaptureBridge.handleIncomingIntent(this, intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        PaymentCaptureBridge.handleIncomingIntent(this, intent)
    }

    override fun onDestroy() {
        PaymentCaptureBridge.detach(this)
        super.onDestroy()
    }
}
