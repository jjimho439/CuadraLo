import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/services/flutter_device_contacts_gateway.dart';
import '../../data/services/local_notification_service.dart';
import '../../data/services/native_payment_capture_service.dart';
import '../../domain/entities/detected_expense_draft.dart';
import '../../domain/entities/expense.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/services/device_contacts_gateway.dart';
import '../controllers/dashboard_controller.dart';
import '../utils/formatters.dart';
import '../widgets/detected_expenses_inbox_sheet.dart';
import '../widgets/expenses_tab_view.dart';
import '../widgets/notification_listener_setup_sheet.dart';
import '../widgets/pending_summary_card.dart';
import '../widgets/people_tab_view.dart';
import '../widgets/settle_debt_sheet.dart';
import '../widgets/shortcuts_setup_sheet.dart';
import '../widgets/split_expense_sheet.dart';

/// Pantalla principal del Dashboard de CuadraLo.
///
/// Recibe únicamente las interfaces abstractas de repositorio y servicios para
/// mantener el desacoplamiento total respecto a SQLite y plugins nativos.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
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
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final DashboardController _controller;
  late final DeviceContactsGateway _deviceContactsGateway;
  StreamSubscription<DetectedExpenseDraft>? _captureSubscription;
  List<DetectedExpenseDraft> _pendingDrafts = const [];
  bool _isShowingSheet = false;
  bool _isShortcutsReminderDismissed = false;
  bool _isNotificationListenerEnabled = false;
  bool _hasCheckedNotificationListener = false;
  bool _isAndroidListenerReminderDismissed = false;

  bool get _hasApplePayExpenses => _controller.expenses.any(
        (item) => item.expense.source == ExpenseSource.applePay,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = DashboardController(
      contactRepository: widget.contactRepository,
      expenseRepository: widget.expenseRepository,
    );
    _deviceContactsGateway =
        widget.deviceContactsGateway ?? const FlutterDeviceContactsGateway();

    _controller.load();
    _setupPaymentCapture();
    _requestNotificationPermissionsSilently();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshNotificationListenerStatus());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _captureSubscription?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshPendingDrafts());
      unawaited(_refreshNotificationListenerStatus());
    }
  }

  void _setupPaymentCapture() {
    final captureService = widget.paymentCaptureService;
    if (captureService == null) return;

    captureService.initialize();
    _captureSubscription = captureService.onDetectedExpenseOpened.listen(
      (draft) async {
        await _refreshPendingDrafts();
        await _openSplitExpenseSheet(draft: draft);
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _refreshPendingDrafts();
      final initialDraft = await captureService.consumeInitialDetectedExpense();
      if (initialDraft != null && mounted) {
        await _openSplitExpenseSheet(draft: initialDraft);
      }
    });
  }

  Future<void> _refreshPendingDrafts() async {
    final captureService = widget.paymentCaptureService;
    if (captureService == null) return;

    final pending = await captureService.getPendingExpenses();
    if (!mounted) return;
    setState(() {
      _pendingDrafts = pending;
    });
  }

  Future<void> _refreshDashboardAndPending() async {
    await Future.wait([
      _controller.load(),
      _refreshPendingDrafts(),
    ]);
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

    _showSnackBar(
      granted
          ? 'Notificaciones activadas para avisarte al detectar pagos.'
          : 'Activa las notificaciones en Ajustes para recibir avisos de pagos.',
    );
  }

  Future<void> _openSplitExpenseSheet({DetectedExpenseDraft? draft}) async {
    if (!mounted || _isShowingSheet) return;
    _isShowingSheet = true;

    try {
      final outcome = await SplitExpenseSheet.show(
        context,
        controller: _controller,
        deviceContactsGateway: _deviceContactsGateway,
        draft: draft,
      );

      if (draft != null &&
          (outcome == SplitExpenseSheetOutcome.saved ||
              outcome == SplitExpenseSheetOutcome.discarded)) {
        await widget.paymentCaptureService?.clearPendingExpense(draft.id);
        await _refreshPendingDrafts();
      }

      if (!mounted) return;
      if (outcome == SplitExpenseSheetOutcome.saved) {
        _showSnackBar('Gasto compartido guardado correctamente.');
      } else if (outcome == SplitExpenseSheetOutcome.discarded) {
        _showSnackBar('Gasto detectado descartado.');
      }
    } finally {
      _isShowingSheet = false;
    }
  }

  Future<void> _openDetectedExpensesInbox() async {
    if (!mounted || _isShowingSheet) return;
    _isShowingSheet = true;

    DetectedExpenseDraft? draftToSplit;
    try {
      await _refreshPendingDrafts();
      if (!mounted) return;

      draftToSplit = await DetectedExpensesInboxSheet.show(
        context,
        initialDrafts: _pendingDrafts,
        onDiscardDraft: (draft) async {
          await widget.paymentCaptureService?.clearPendingExpense(draft.id);
          await _refreshPendingDrafts();
        },
        onClearAll: () async {
          await widget.paymentCaptureService?.clearAllPendingExpenses();
          await _refreshPendingDrafts();
        },
      );
    } finally {
      _isShowingSheet = false;
    }

    if (draftToSplit != null && mounted) {
      await _openSplitExpenseSheet(draft: draftToSplit);
    }
  }

  Future<bool> _handleOpenShortcutsApp() {
    final customOpener = widget.onOpenShortcuts;
    if (customOpener != null) {
      return customOpener();
    }
    final captureService = widget.paymentCaptureService;
    if (captureService != null) {
      return captureService.openShortcutsApp();
    }
    return NativePaymentCaptureService.launchShortcutsApp();
  }

  Future<void> _openShortcutsSetupSheet() async {
    if (!mounted ||
        _isShowingSheet ||
        Theme.of(context).platform != TargetPlatform.iOS) {
      return;
    }
    _isShowingSheet = true;

    try {
      await ShortcutsSetupSheet.show(
        context,
        onOpenShortcuts: _handleOpenShortcutsApp,
      );
    } finally {
      _isShowingSheet = false;
    }
  }

  Future<bool> _handleCheckNotificationListenerEnabled() {
    final customChecker = widget.onCheckNotificationListenerEnabled;
    if (customChecker != null) {
      return customChecker();
    }
    final captureService = widget.paymentCaptureService;
    if (captureService != null) {
      return captureService.isNotificationListenerEnabled();
    }
    return NativePaymentCaptureService.checkNotificationListenerEnabled();
  }

  Future<bool> _handleOpenNotificationListenerSettings() {
    final customOpener = widget.onOpenNotificationListenerSettings;
    if (customOpener != null) {
      return customOpener();
    }
    final captureService = widget.paymentCaptureService;
    if (captureService != null) {
      return captureService.openNotificationListenerSettings();
    }
    return NativePaymentCaptureService.launchNotificationListenerSettings();
  }

  Future<void> _refreshNotificationListenerStatus() async {
    if (!mounted || Theme.of(context).platform != TargetPlatform.android) return;

    var enabled = false;
    try {
      enabled = await _handleCheckNotificationListenerEnabled();
    } catch (_) {
      enabled = false;
    }

    if (!mounted) return;
    setState(() {
      _isNotificationListenerEnabled = enabled;
      _hasCheckedNotificationListener = true;
    });
  }

  Future<void> _openNotificationListenerSettingsDirect() async {
    if (!mounted || Theme.of(context).platform != TargetPlatform.android) return;

    var opened = false;
    try {
      opened = await _handleOpenNotificationListenerSettings();
    } catch (_) {
      opened = false;
    }

    if (!mounted) return;
    if (!opened) {
      _showSnackBar(
        'No se pudieron abrir los ajustes de Acceso a notificaciones.',
      );
    }
  }

  Future<void> _openNotificationListenerSetupSheet() async {
    if (!mounted ||
        _isShowingSheet ||
        Theme.of(context).platform != TargetPlatform.android) {
      return;
    }
    _isShowingSheet = true;

    try {
      await _refreshNotificationListenerStatus();
      if (!mounted) return;

      final updatedStatus = await NotificationListenerSetupSheet.show(
        context,
        initialEnabled: _isNotificationListenerEnabled,
        onCheckEnabled: _handleCheckNotificationListenerEnabled,
        onOpenSettings: _handleOpenNotificationListenerSettings,
      );
      if (updatedStatus != null && mounted) {
        setState(() {
          _isNotificationListenerEnabled = updatedStatus;
          _hasCheckedNotificationListener = true;
        });
      }
    } finally {
      _isShowingSheet = false;
    }
  }

  Future<void> _handleSettleAllForPerson(PersonDebtSummary person) async {
    final count = person.pendingSplits.length;
    final selection = await SettleDebtSheet.show(
      context,
      title: 'Liquidar todo con ${person.contact.displayName}',
      subtitle:
          '$count ${count == 1 ? 'gasto pendiente' : 'gastos pendientes'}',
      amount: person.totalPending,
    );
    if (selection == null || !mounted) return;

    await _controller.settleAllForContact(
      contactId: person.contact.id,
      paymentMethod: selection.paymentMethod,
      settledAt: selection.settledAt,
    );
    if (!mounted) return;

    _showSnackBar(
      'Cobro de ${SpanishFormatters.formatCurrency(person.totalPending)} '
      'a ${person.contact.displayName} registrado por '
      '${SpanishFormatters.paymentMethodLabel(selection.paymentMethod)}.',
    );
  }

  Future<void> _handleSettleSingleSplit({
    required String contactName,
    required String merchant,
    required String splitId,
    required double amount,
  }) async {
    final selection = await SettleDebtSheet.show(
      context,
      title: 'Cobrar a $contactName',
      subtitle: merchant,
      amount: amount,
    );
    if (selection == null || !mounted) return;

    await _controller.settleSplit(
      splitId: splitId,
      paymentMethod: selection.paymentMethod,
      settledAt: selection.settledAt,
    );
    if (!mounted) return;

    _showSnackBar(
      'Deuda de $contactName en $merchant marcada como pagada.',
    );
  }

  Future<void> _handleRevertSplit(
    ExpenseWithSplits expense,
    SplitWithContact splitItem,
  ) async {
    await _controller.revertSplitSettlement(splitItem.split.id);
    if (!mounted) return;
    _showSnackBar(
      'Cobro de ${splitItem.contact.displayName} revertido a pendiente.',
    );
  }

  Future<void> _handleDeleteExpense(ExpenseWithSplits item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar gasto'),
        content: Text(
          '¿Seguro que deseas eliminar "${item.expense.merchant}" '
          '(${SpanishFormatters.formatCurrency(item.expense.totalAmount)}) '
          'y todas sus deudas asociadas?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    await _controller.deleteExpense(item.expense.id);
    if (!mounted) return;
    _showSnackBar('Gasto eliminado.');
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildIosShortcutsReminderCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openShortcutsSetupSheet,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: colorScheme.secondaryContainer,
                  foregroundColor: colorScheme.onSecondaryContainer,
                  child: const Icon(Icons.bolt_outlined, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Activa la captura con Apple Pay',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Configura Atajos en 3 pasos para detectar tus pagos automáticamente.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: _openShortcutsSetupSheet,
                  child: const Text('Ver guía'),
                ),
                IconButton(
                  tooltip: 'Ocultar recordatorio',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    setState(() {
                      _isShortcutsReminderDismissed = true;
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAndroidNotificationListenerCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openNotificationListenerSetupSheet,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: colorScheme.secondaryContainer,
                  foregroundColor: colorScheme.onSecondaryContainer,
                  child: const Icon(Icons.notification_add_outlined, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Activa la detección de pagos',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Concede acceso a notificaciones para capturar pagos de Google Wallet y tus bancos.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: _openNotificationListenerSettingsDirect,
                  child: const Text('Abrir ajustes'),
                ),
                IconButton(
                  tooltip: 'Ocultar aviso',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    setState(() {
                      _isAndroidListenerReminderDismissed = true;
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isIOS = platform == TargetPlatform.iOS;
    final isAndroid = platform == TargetPlatform.android;

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final showIosShortcutsReminder = isIOS &&
            !_isShortcutsReminderDismissed &&
            _pendingDrafts.isEmpty &&
            !_hasApplePayExpenses;
        final showAndroidListenerReminder = isAndroid &&
            _hasCheckedNotificationListener &&
            !_isNotificationListenerEnabled &&
            !_isAndroidListenerReminderDismissed;

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('CuadraLo'),
              actions: [
                if (widget.paymentCaptureService != null)
                  IconButton(
                    tooltip: 'Pagos detectados',
                    icon: Badge.count(
                      count: _pendingDrafts.length,
                      isLabelVisible: _pendingDrafts.isNotEmpty,
                      child: const Icon(Icons.inbox_outlined),
                    ),
                    onPressed: _openDetectedExpensesInbox,
                  ),
                if (isIOS)
                  IconButton(
                    tooltip: 'Configurar Atajos de Apple',
                    icon: const Icon(Icons.bolt_outlined),
                    onPressed: _openShortcutsSetupSheet,
                  ),
                if (isAndroid)
                  IconButton(
                    tooltip: 'Acceso a notificaciones',
                    icon: Badge(
                      isLabelVisible: _hasCheckedNotificationListener &&
                          !_isNotificationListenerEnabled,
                      child: Icon(
                        _isNotificationListenerEnabled
                            ? Icons.notifications_active_outlined
                            : Icons.notification_add_outlined,
                      ),
                    ),
                    onPressed: _openNotificationListenerSetupSheet,
                  ),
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
            body: Column(
              children: [
                PendingSummaryCard(summary: _controller.summary),
                // Guía de configuración específica por plataforma:
                // - iOS: automatización de Apple Atajos (Cartera / Transacción).
                // - Android: acceso a notificaciones del sistema (NotificationListenerService).
                if (showIosShortcutsReminder)
                  _buildIosShortcutsReminderCard(context),
                if (showAndroidListenerReminder)
                  _buildAndroidNotificationListenerCard(context),
                if (_controller.isLoading &&
                    _controller.expenses.isEmpty &&
                    _controller.peopleDebts.isEmpty)
                  const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_controller.errorMessage != null)
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _controller.errorMessage!,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _controller.load,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: TabBarView(
                      children: [
                        PeopleTabView(
                          peopleDebts: _controller.peopleDebts,
                          onRefresh: _refreshDashboardAndPending,
                          onSettleAll: _handleSettleAllForPerson,
                          onSettleSplit: (person, item) =>
                              _handleSettleSingleSplit(
                            contactName: person.contact.displayName,
                            merchant: item.expense.merchant,
                            splitId: item.split.id,
                            amount: item.split.amountOwed,
                          ),
                        ),
                        ExpensesTabView(
                          expenses: _controller.expenses,
                          onRefresh: _refreshDashboardAndPending,
                          onSettleSplit: (expense, splitItem) =>
                              _handleSettleSingleSplit(
                            contactName: splitItem.contact.displayName,
                            merchant: expense.expense.merchant,
                            splitId: splitItem.split.id,
                            amount: splitItem.split.amountOwed,
                          ),
                          onRevertSplit: _handleRevertSplit,
                          onDeleteExpense: _handleDeleteExpense,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => _openSplitExpenseSheet(),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo gasto'),
            ),
          ),
        );
      },
    );
  }
}
