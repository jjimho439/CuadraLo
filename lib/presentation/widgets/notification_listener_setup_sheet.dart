import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/services/native_payment_capture_service.dart';

/// Hoja modal exclusiva de Android para comprobar y conceder el permiso de
/// **Acceso a notificaciones** (`Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS`)
/// necesario para detectar pagos de Google Wallet y apps bancarias.
class NotificationListenerSetupSheet extends StatefulWidget {
  const NotificationListenerSetupSheet({
    super.key,
    required this.initialEnabled,
    this.onCheckEnabled,
    this.onOpenSettings,
  });

  /// Estado inicial conocido del permiso de Acceso a notificaciones.
  final bool initialEnabled;

  /// Comprueba si el servicio `NotificationListenerService` está activo.
  final Future<bool> Function()? onCheckEnabled;

  /// Abre los ajustes de Acceso a notificaciones del sistema Android.
  final Future<bool> Function()? onOpenSettings;

  /// Muestra la guía únicamente cuando la plataforma activa es Android.
  ///
  /// Devuelve el último estado conocido del permiso al cerrar la hoja modal.
  static Future<bool?> show(
    BuildContext context, {
    required bool initialEnabled,
    Future<bool> Function()? onCheckEnabled,
    Future<bool> Function()? onOpenSettings,
  }) {
    if (Theme.of(context).platform != TargetPlatform.android) {
      return Future<bool?>.value();
    }

    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => NotificationListenerSetupSheet(
        initialEnabled: initialEnabled,
        onCheckEnabled: onCheckEnabled,
        onOpenSettings: onOpenSettings,
      ),
    );
  }

  @override
  State<NotificationListenerSetupSheet> createState() =>
      _NotificationListenerSetupSheetState();
}

class _NotificationListenerSetupSheetState
    extends State<NotificationListenerSetupSheet>
    with WidgetsBindingObserver {
  late bool _isEnabled;
  bool _isChecking = false;
  bool _isOpeningSettings = false;
  String? _feedbackMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isEnabled = widget.initialEnabled;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_handleCheckStatus());
    }
  }

  Future<void> _handleCheckStatus() async {
    if (_isChecking) return;
    setState(() {
      _isChecking = true;
    });

    var enabled = _isEnabled;
    try {
      final checker = widget.onCheckEnabled ??
          NativePaymentCaptureService.checkNotificationListenerEnabled;
      enabled = await checker();
    } catch (_) {
      enabled = false;
    }

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _isEnabled = enabled;
      if (enabled) {
        _feedbackMessage = null;
      }
    });
  }

  Future<void> _handleOpenSettings() async {
    if (_isOpeningSettings) return;
    setState(() {
      _isOpeningSettings = true;
      _feedbackMessage = null;
    });

    var opened = false;
    try {
      final opener = widget.onOpenSettings ??
          NativePaymentCaptureService.launchNotificationListenerSettings;
      opened = await opener();
    } catch (_) {
      opened = false;
    }

    if (!mounted) return;
    setState(() {
      _isOpeningSettings = false;
      if (!opened) {
        _feedbackMessage =
            'No se pudieron abrir los ajustes de Acceso a notificaciones. '
            'Ábrelos manualmente desde Ajustes > Notificaciones > Acceso a notificaciones.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: _isEnabled
                        ? colorScheme.primaryContainer
                        : colorScheme.secondaryContainer,
                    foregroundColor: _isEnabled
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSecondaryContainer,
                    child: Icon(
                      _isEnabled
                          ? Icons.notifications_active_outlined
                          : Icons.notification_add_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Acceso a notificaciones',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Detecta pagos de Google Wallet y tus apps bancarias en segundo plano.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(_isEnabled),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isEnabled
                      ? colorScheme.primaryContainer.withValues(alpha: 0.6)
                      : colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isEnabled
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      size: 20,
                      color: _isEnabled
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEnabled
                                ? 'Permiso concedido'
                                : 'Permiso pendiente de activar',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isEnabled
                                ? 'CuadraLo ya puede leer notificaciones de pago en segundo plano.'
                                : 'Activa CuadraLo en los ajustes de Android para capturar pagos automáticamente.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ListenerStepCard(
                        stepNumber: 1,
                        title: 'Abre Acceso a notificaciones',
                        description:
                            'Pulsa Abrir ajustes para ir directamente a la pantalla de Acceso a notificaciones de Android.',
                      ),
                      const SizedBox(height: 10),
                      const _ListenerStepCard(
                        stepNumber: 2,
                        title: 'Activa CuadraLo en la lista',
                        description:
                            'Busca CuadraLo · Detector de pagos y concede el permiso de lectura de notificaciones.',
                      ),
                      const SizedBox(height: 10),
                      const _ListenerStepCard(
                        stepNumber: 3,
                        title: 'Divide tus pagos al instante',
                        description:
                            'Cada pago con Google Wallet o tu banco (BBVA, Santander, CaixaBank, Revolut, ING...) aparecerá como notificación interactiva y en tu bandeja durante 48 horas.',
                      ),
                      if (_feedbackMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 20,
                                color: colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _feedbackMessage!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _isChecking ? null : _handleCheckStatus,
                    child: Text(
                      _isChecking ? 'Comprobando...' : 'Comprobar estado',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _isOpeningSettings ? null : _handleOpenSettings,
                      icon: _isOpeningSettings
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.settings_outlined, size: 18),
                      label: Text(
                        _isOpeningSettings ? 'Abriendo...' : 'Abrir ajustes',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListenerStepCard extends StatelessWidget {
  const _ListenerStepCard({
    required this.stepNumber,
    required this.title,
    required this.description,
  });

  final int stepNumber;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              child: Text(
                '$stepNumber',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
