import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/services/local_notification_service.dart';
import '../../data/services/native_payment_capture_service.dart';
import '../../domain/entities/detected_expense_draft.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../widgets/detected_expense_sheet.dart';
import '../widgets/empty_state_view.dart';

/// Pantalla principal base de CuadraLo.
///
/// Recibe únicamente las interfaces abstractas de repositorio para garantizar
/// el desacoplamiento total respecto a SQLite, y escucha pagos detectados
/// desde el puente nativo.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.contactRepository,
    required this.expenseRepository,
    this.notificationService,
    this.paymentCaptureService,
  });

  final ContactRepository contactRepository;
  final ExpenseRepository expenseRepository;
  final LocalNotificationService? notificationService;
  final NativePaymentCaptureService? paymentCaptureService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<DetectedExpenseDraft>? _captureSubscription;
  bool _isShowingSheet = false;

  @override
  void initState() {
    super.initState();
    _setupPaymentCapture();
    _requestNotificationPermissionsSilently();
  }

  @override
  void dispose() {
    _captureSubscription?.cancel();
    super.dispose();
  }

  void _setupPaymentCapture() {
    final captureService = widget.paymentCaptureService;
    if (captureService == null) return;

    captureService.initialize();
    _captureSubscription = captureService.onDetectedExpenseOpened.listen(
      _openDetectedExpenseSheet,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initialDraft = await captureService.consumeInitialDetectedExpense();
      if (initialDraft != null && mounted) {
        await _openDetectedExpenseSheet(initialDraft);
      }
    });
  }

  Future<void> _requestNotificationPermissionsSilently() async {
    final notificationService = widget.notificationService;
    if (notificationService == null) return;
    try {
      await notificationService.requestPermissions();
    } catch (_) {
      // No interrumpir el arranque si la plataforma no soporta el diálogo.
    }
  }

  Future<void> _onNotificationPermissionPressed() async {
    final notificationService = widget.notificationService;
    if (notificationService == null) return;

    final granted = await notificationService.requestPermissions();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          granted
              ? 'Notificaciones activadas para avisarte al detectar pagos.'
              : 'Activa las notificaciones en Ajustes del iPhone para recibir avisos de Apple Pay.',
        ),
      ),
    );
  }

  Future<void> _openDetectedExpenseSheet(DetectedExpenseDraft draft) async {
    if (!mounted || _isShowingSheet) return;
    _isShowingSheet = true;

    try {
      final action = await showModalBottomSheet<DetectedExpenseSheetAction>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => DetectedExpenseSheet(draft: draft),
      );

      if (action == DetectedExpenseSheetAction.discard) {
        await widget.paymentCaptureService?.clearPendingExpense(draft.id);
      }
    } finally {
      _isShowingSheet = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('CuadraLo'),
          actions: [
            if (widget.notificationService != null)
              IconButton(
                tooltip: 'Permisos de notificaciones',
                icon: const Icon(Icons.notifications_outlined),
                onPressed: _onNotificationPermissionPressed,
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Personas'),
              Tab(text: 'Gastos'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            EmptyStateView(
              icon: Icons.people_outline,
              title: 'Sin deudas pendientes',
              subtitle:
                  'Aquí verás cuánto te debe cada persona cuando registres gastos compartidos.',
            ),
            EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'Todavía no hay gastos',
              subtitle:
                  'Los pagos que decidas compartir aparecerán ordenados cronológicamente aquí.',
            ),
          ],
        ),
      ),
    );
  }
}
