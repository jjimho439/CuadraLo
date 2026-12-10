import 'package:material_ui/material_ui.dart';

import '../../data/services/local_notification_service.dart';
import '../../data/services/native_payment_capture_service.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/services/device_contacts_gateway.dart';
import 'screens/home_screen.dart';

/// Raíz de la interfaz de usuario de CuadraLo.
class CuadraLoApp extends StatelessWidget {
  const CuadraLoApp({
    super.key,
    required this.contactRepository,
    required this.expenseRepository,
    this.notificationService,
    this.paymentCaptureService,
    this.deviceContactsGateway,
    this.onOpenShortcuts,
    this.onCheckNotificationListenerEnabled,
    this.onOpenNotificationListenerSettings,
  });

  final ContactRepository contactRepository;
  final ExpenseRepository expenseRepository;
  final LocalNotificationService? notificationService;
  final NativePaymentCaptureService? paymentCaptureService;
  final DeviceContactsGateway? deviceContactsGateway;
  final Future<bool> Function()? onOpenShortcuts;
  final Future<bool> Function()? onCheckNotificationListenerEnabled;
  final Future<bool> Function()? onOpenNotificationListenerSettings;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CuadraLo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: HomeScreen(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        notificationService: notificationService,
        paymentCaptureService: paymentCaptureService,
        deviceContactsGateway: deviceContactsGateway,
        onOpenShortcuts: onOpenShortcuts,
        onCheckNotificationListenerEnabled: onCheckNotificationListenerEnabled,
        onOpenNotificationListenerSettings: onOpenNotificationListenerSettings,
      ),
    );
  }
}
