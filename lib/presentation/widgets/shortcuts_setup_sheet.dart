import 'package:material_ui/material_ui.dart';

import '../../data/services/native_payment_capture_service.dart';

/// Hoja modal exclusiva de iOS con la guía visual en 3 pasos para configurar
/// la automatización personal de Apple Pay en la app **Atajos**.
class ShortcutsSetupSheet extends StatefulWidget {
  const ShortcutsSetupSheet({
    super.key,
    this.onOpenShortcuts,
  });

  /// Función encargada de abrir el esquema `shortcuts://`.
  ///
  /// Si se omite, utiliza [NativePaymentCaptureService.launchShortcutsApp].
  final Future<bool> Function()? onOpenShortcuts;

  /// Muestra la guía de Atajos únicamente cuando la plataforma activa es iOS.
  static Future<void> show(
    BuildContext context, {
    Future<bool> Function()? onOpenShortcuts,
  }) {
    if (Theme.of(context).platform != TargetPlatform.iOS) {
      return Future<void>.value();
    }

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => ShortcutsSetupSheet(
        onOpenShortcuts: onOpenShortcuts,
      ),
    );
  }

  @override
  State<ShortcutsSetupSheet> createState() => _ShortcutsSetupSheetState();
}

class _ShortcutsSetupSheetState extends State<ShortcutsSetupSheet> {
  bool _isOpeningShortcuts = false;
  String? _launchFeedbackMessage;

  Future<void> _handleOpenShortcuts() async {
    if (_isOpeningShortcuts) return;
    setState(() {
      _isOpeningShortcuts = true;
      _launchFeedbackMessage = null;
    });

    var opened = false;
    try {
      final opener = widget.onOpenShortcuts ??
          NativePaymentCaptureService.launchShortcutsApp;
      opened = await opener();
    } catch (_) {
      opened = false;
    }

    if (!mounted) return;
    setState(() {
      _isOpeningShortcuts = false;
      if (!opened) {
        _launchFeedbackMessage =
            'No se pudo abrir la app Atajos en este dispositivo. '
            'Comprueba que la app Atajos de Apple esté instalada o ábrela manualmente para completar los 3 pasos.';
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
                    backgroundColor: colorScheme.primaryContainer,
                    foregroundColor: colorScheme.onPrimaryContainer,
                    child: const Icon(Icons.bolt_outlined),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Configurar Atajos de Apple',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Detecta tus pagos con Apple Pay en segundo plano en solo 3 pasos.',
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
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _ShortcutStepCard(
                        stepNumber: 1,
                        icon: Icons.credit_card_outlined,
                        title: 'Crea una automatización de Transacción',
                        description:
                            'En la app Atajos, entra en Automatización > + > Transacción (en Cartera) y selecciona las tarjetas que usas habitualmente.',
                        highlights: [
                          'Atajos',
                          'Automatización',
                          '+',
                          'Transacción',
                        ],
                      ),
                      const SizedBox(height: 12),
                      const _ShortcutStepCard(
                        stepNumber: 2,
                        icon: Icons.flash_on_outlined,
                        title: 'Activa Ejecutar inmediatamente',
                        description:
                            'Marca Ejecutar inmediatamente para que CuadraLo lance el aviso al instante sin pedirte confirmación en cada pago.',
                        highlights: [
                          'Ejecutar inmediatamente',
                        ],
                      ),
                      const SizedBox(height: 12),
                      const _ShortcutStepCard(
                        stepNumber: 3,
                        icon: Icons.link_outlined,
                        title: 'Añade la acción de CuadraLo',
                        description:
                            'Añade la acción Registrar gasto detectado de CuadraLo y vincula las variables Importe y Comercio de la transacción.',
                        highlights: [
                          'Registrar gasto detectado',
                          'Importe',
                          'Comercio',
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Los pagos detectados se guardan temporalmente durante 48 horas y solo se añaden a tus gastos si decides dividirlos.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_launchFeedbackMessage != null) ...[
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
                                  _launchFeedbackMessage!,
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
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Entendido'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _isOpeningShortcuts ? null : _handleOpenShortcuts,
                      icon: _isOpeningShortcuts
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.open_in_new, size: 18),
                      label: Text(
                        _isOpeningShortcuts ? 'Abriendo...' : 'Abrir Atajos',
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

class _ShortcutStepCard extends StatelessWidget {
  const _ShortcutStepCard({
    required this.stepNumber,
    required this.icon,
    required this.title,
    required this.description,
    required this.highlights,
  });

  final int stepNumber;
  final IconData icon;
  final String title;
  final String description;
  final List<String> highlights;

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
              radius: 15,
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              child: Text(
                '$stepNumber',
                style: theme.textTheme.labelLarge?.copyWith(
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
                  Row(
                    children: [
                      Icon(icon, size: 18, color: colorScheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  if (highlights.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: highlights.map((label) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.secondaryContainer
                                .withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
