import 'dart:async';

import 'package:flutter/services.dart';

import '../../domain/entities/detected_expense_draft.dart';
import '../../domain/entities/expense.dart';

/// Puente de comunicación con los sensores nativos de captura de pagos
/// (AppIntents + deep link en iOS; NotificationListenerService en Android).
class NativePaymentCaptureService {
  NativePaymentCaptureService({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.cuadralo/payment_capture';
  static const String onDetectedExpenseOpenedMethod = 'onDetectedExpenseOpened';
  static const String consumeInitialDetectedExpenseMethod =
      'consumeInitialDetectedExpense';
  static const String clearPendingExpenseMethod = 'clearPendingExpense';
  static const String getPendingExpensesMethod = 'getPendingExpenses';
  static const String clearAllPendingExpensesMethod = 'clearAllPendingExpenses';
  static const String openShortcutsAppMethod = 'openShortcutsApp';
  static const String isNotificationListenerEnabledMethod =
      'isNotificationListenerEnabled';
  static const String openNotificationListenerSettingsMethod =
      'openNotificationListenerSettings';

  final MethodChannel _channel;
  final StreamController<DetectedExpenseDraft> _controller =
      StreamController<DetectedExpenseDraft>.broadcast();

  bool _isInitialized = false;

  /// Flujo de borradores recibidos cuando la app ya está abierta (*warm start*).
  Stream<DetectedExpenseDraft> get onDetectedExpenseOpened =>
      _controller.stream;

  /// Registra el receptor de llamadas entrantes desde el lado nativo.
  void initialize() {
    if (_isInitialized) return;
    _channel.setMethodCallHandler(_handleNativeCall);
    _isInitialized = true;
  }

  /// Consume el borrador pendiente si la app fue abierta desde una notificación
  /// o deep link `cuadralo://split` en arranque en frío (*cold start*).
  Future<DetectedExpenseDraft?> consumeInitialDetectedExpense() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        consumeInitialDetectedExpenseMethod,
      );
      return parseDraft(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Devuelve los borradores de pagos detectados vigentes (últimas 48 horas),
  /// ordenados del más reciente al más antiguo.
  Future<List<DetectedExpenseDraft>> getPendingExpenses() async {
    try {
      final rawList = await _channel.invokeMethod<dynamic>(
        getPendingExpensesMethod,
      );
      if (rawList is! List) return const [];

      final drafts = <DetectedExpenseDraft>[];
      for (final item in rawList) {
        final draft = parseDraft(item);
        if (draft != null) {
          drafts.add(draft);
        }
      }
      drafts.sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
      return drafts;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Elimina un borrador temporal del almacén nativo una vez confirmado o descartado.
  Future<void> clearPendingExpense(String id) async {
    try {
      await _channel.invokeMethod<void>(
        clearPendingExpenseMethod,
        <String, dynamic>{'id': id},
      );
    } on MissingPluginException {
      // Plataforma sin canal nativo implementado todavía (p. ej. tests o desktop).
    } on PlatformException {
      // No bloquear la UI si el almacén nativo ya eliminó el borrador.
    }
  }

  /// Elimina todos los borradores temporales pendientes del almacén nativo.
  Future<void> clearAllPendingExpenses() async {
    try {
      await _channel.invokeMethod<void>(clearAllPendingExpensesMethod);
    } on MissingPluginException {
      // Plataforma sin canal nativo implementado todavía (p. ej. tests o desktop).
    } on PlatformException {
      // No bloquear la UI si el almacén nativo ya estaba vacío.
    }
  }

  /// Intenta abrir la app nativa de Apple Atajos (`shortcuts://`) en iOS.
  ///
  /// Devuelve `true` si iOS pudo lanzarla y `false` de forma segura si no está
  /// disponible o no se pudo abrir, sin propagar excepciones.
  Future<bool> openShortcutsApp() {
    return launchShortcutsApp(channel: _channel);
  }

  /// Variante estática para abrir `shortcuts://` sin crear suscripciones de stream.
  static Future<bool> launchShortcutsApp({MethodChannel? channel}) async {
    final targetChannel = channel ?? const MethodChannel(channelName);
    try {
      final opened = await targetChannel.invokeMethod<bool>(
        openShortcutsAppMethod,
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Comprueba en Android si el servicio de **Acceso a notificaciones** tiene
  /// permiso concedido por el usuario.
  Future<bool> isNotificationListenerEnabled() {
    return checkNotificationListenerEnabled(channel: _channel);
  }

  /// Variante estática para comprobar el permiso de **Acceso a notificaciones**
  /// en Android sin crear suscripciones de stream.
  static Future<bool> checkNotificationListenerEnabled({
    MethodChannel? channel,
  }) async {
    final targetChannel = channel ?? const MethodChannel(channelName);
    try {
      final enabled = await targetChannel.invokeMethod<bool>(
        isNotificationListenerEnabledMethod,
      );
      return enabled ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Abre los ajustes del sistema de **Acceso a notificaciones** en Android
  /// (`Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS`).
  Future<bool> openNotificationListenerSettings() {
    return launchNotificationListenerSettings(channel: _channel);
  }

  /// Variante estática para abrir los ajustes de **Acceso a notificaciones**
  /// en Android de forma segura sin propagar excepciones.
  static Future<bool> launchNotificationListenerSettings({
    MethodChannel? channel,
  }) async {
    final targetChannel = channel ?? const MethodChannel(channelName);
    try {
      final opened = await targetChannel.invokeMethod<bool>(
        openNotificationListenerSettingsMethod,
      );
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Libera los recursos y desregistra el listener del `MethodChannel`.
  Future<void> dispose() async {
    if (_isInitialized) {
      _channel.setMethodCallHandler(null);
      _isInitialized = false;
    }
    await _controller.close();
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != onDetectedExpenseOpenedMethod) {
      return;
    }

    final draft = parseDraft(call.arguments);
    if (draft != null && !_controller.isClosed) {
      _controller.add(draft);
    }
  }

  /// Convierte de forma segura el mapa enviado por iOS/Android en un [DetectedExpenseDraft].
  static DetectedExpenseDraft? parseDraft(dynamic raw) {
    if (raw is! Map) return null;

    final id = raw['id']?.toString().trim() ?? '';
    final merchant = raw['merchant']?.toString().trim() ?? '';
    final rawAmount = raw['amount'];
    final amount = rawAmount is num
        ? rawAmount.toDouble()
        : double.tryParse(rawAmount?.toString() ?? '');

    if (id.isEmpty || amount == null || !amount.isFinite || amount <= 0) {
      return null;
    }

    final currencyCode =
        raw['currencyCode']?.toString().trim().toUpperCase();
    final rawSource = raw['source']?.toString().trim() ?? '';
    final source = _parseSource(rawSource);

    final rawDate = raw['detectedAt']?.toString();
    final detectedAt =
        (rawDate != null ? DateTime.tryParse(rawDate) : null) ?? DateTime.now();

    return DetectedExpenseDraft(
      id: id,
      merchant: merchant.isEmpty ? 'Comercio desconocido' : merchant,
      amount: amount,
      currencyCode:
          (currencyCode != null && currencyCode.isNotEmpty) ? currencyCode : 'EUR',
      source: source,
      detectedAt: detectedAt,
    );
  }

  static ExpenseSource _parseSource(String value) {
    for (final candidate in ExpenseSource.values) {
      if (candidate.value == value) {
        return candidate;
      }
    }
    return ExpenseSource.applePay;
  }
}
