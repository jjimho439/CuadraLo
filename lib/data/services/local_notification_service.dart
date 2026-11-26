import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Servicio encargado de configurar y mostrar las notificaciones locales
/// interactivas de CuadraLo en iOS y Android.
class LocalNotificationService {
  LocalNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String detectedExpensesChannelId = 'cuadralo_detected_expenses';
  static const String detectedExpensesChannelName = 'Pagos detectados';
  static const String detectedExpensesChannelDescription =
      'Avisos interactivos para dividir pagos detectados automáticamente';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  /// Inicializa el plugin de notificaciones locales para Android e iOS/macOS.
  ///
  /// Los permisos en iOS no se solicitan automáticamente aquí para poder
  /// pedirlos de forma explícita con [requestPermissions] en el onboarding.
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onNotificationResponse,
  }) async {
    if (_isInitialized) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initializationSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _plugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: onNotificationResponse,
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            detectedExpensesChannelId,
            detectedExpensesChannelName,
            description: detectedExpensesChannelDescription,
            importance: Importance.high,
          ),
        );

    _isInitialized = true;
  }

  /// Solicita los permisos de notificación al usuario en la plataforma actual.
  Future<bool> requestPermissions() async {
    final iosImplementation = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (iosImplementation != null) {
      return await iosImplementation.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }

    final androidImplementation = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidImplementation != null) {
      return await androidImplementation.requestNotificationsPermission() ??
          false;
    }

    return true;
  }

  /// Muestra la notificación local interactiva al detectar un pago móvil.
  Future<void> showDetectedExpenseNotification({
    required int id,
    required double amount,
    required String merchant,
    String currencySymbol = '€',
    String? payload,
  }) async {
    final formattedAmount = amount.toStringAsFixed(2).replaceAll('.', ',');

    const notificationDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        detectedExpensesChannelId,
        detectedExpensesChannelName,
        channelDescription: detectedExpensesChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _plugin.show(
      id: id,
      title: 'Gasto detectado',
      body:
          'Se ha detectado un gasto de $formattedAmount $currencySymbol '
          'en $merchant. ¿Deseas registrarlo como pago compartido?',
      notificationDetails: notificationDetails,
      payload: payload,
    );
  }

  /// Devuelve el payload si la app fue abierta pulsando una notificación.
  Future<String?> getInitialNotificationPayload() async {
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      return launchDetails?.notificationResponse?.payload;
    }
    return null;
  }

  Future<void> cancel(int id) => _plugin.cancel(id: id);

  Future<void> cancelAll() => _plugin.cancelAll();
}
