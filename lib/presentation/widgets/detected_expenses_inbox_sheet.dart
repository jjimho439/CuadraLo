import 'package:material_ui/material_ui.dart';

import '../../domain/entities/detected_expense_draft.dart';
import '../utils/formatters.dart';
import 'empty_state_view.dart';

/// Hoja modal con la Bandeja de Pagos Detectados en las últimas 48 horas.
///
/// Permite revisar borradores pendientes de decidir, abrir el modal de reparto
/// precargado (`Dividir`), descartar individualmente o vaciar toda la bandeja.
class DetectedExpensesInboxSheet extends StatefulWidget {
  const DetectedExpensesInboxSheet({
    super.key,
    required this.initialDrafts,
    required this.onDiscardDraft,
    required this.onClearAll,
    this.now,
  });

  final List<DetectedExpenseDraft> initialDrafts;
  final Future<void> Function(DetectedExpenseDraft draft) onDiscardDraft;
  final Future<void> Function() onClearAll;

  /// Referencia opcional de fecha/hora para formatear el tiempo transcurrido
  /// de forma determinista en pruebas.
  final DateTime? now;

  /// Abre la hoja modal y devuelve el [DetectedExpenseDraft] seleccionado si el
  /// usuario pulsó `Dividir`, o `null` si cerró la bandeja sin dividir ninguno.
  static Future<DetectedExpenseDraft?> show(
    BuildContext context, {
    required List<DetectedExpenseDraft> initialDrafts,
    required Future<void> Function(DetectedExpenseDraft draft) onDiscardDraft,
    required Future<void> Function() onClearAll,
    DateTime? now,
  }) {
    return showModalBottomSheet<DetectedExpenseDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => DetectedExpensesInboxSheet(
        initialDrafts: initialDrafts,
        onDiscardDraft: onDiscardDraft,
        onClearAll: onClearAll,
        now: now,
      ),
    );
  }

  @override
  State<DetectedExpensesInboxSheet> createState() =>
      _DetectedExpensesInboxSheetState();
}

class _DetectedExpensesInboxSheetState
    extends State<DetectedExpensesInboxSheet> {
  late List<DetectedExpenseDraft> _drafts;
  final Set<String> _discardingIds = <String>{};
  bool _isClearingAll = false;

  @override
  void initState() {
    super.initState();
    _drafts = List<DetectedExpenseDraft>.from(widget.initialDrafts);
  }

  Future<void> _handleDiscard(DetectedExpenseDraft draft) async {
    if (_isClearingAll || _discardingIds.contains(draft.id)) return;
    setState(() => _discardingIds.add(draft.id));

    try {
      await widget.onDiscardDraft(draft);
      if (!mounted) return;
      setState(() {
        _drafts.removeWhere((item) => item.id == draft.id);
      });
    } finally {
      if (mounted) {
        setState(() => _discardingIds.remove(draft.id));
      }
    }
  }

  Future<void> _handleClearAll() async {
    if (_isClearingAll || _drafts.isEmpty) return;
    setState(() => _isClearingAll = true);

    try {
      await widget.onClearAll();
      if (!mounted) return;
      setState(() {
        _drafts.clear();
      });
    } finally {
      if (mounted) {
        setState(() => _isClearingAll = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pagos detectados',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pagos capturados en las últimas 48 horas pendientes de revisar.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_drafts.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _isClearingAll ? null : _handleClearAll,
                      child: const Text('Limpiar todo'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              if (_drafts.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: EmptyStateView(
                    icon: Icons.inbox_outlined,
                    title: 'Sin pagos pendientes',
                    subtitle:
                        'Los pagos detectados con el móvil en las últimas 48 horas aparecerán aquí para dividirlos cuando quieras.',
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final draft = _drafts[index];
                      final isBusy =
                          _isClearingAll || _discardingIds.contains(draft.id);
                      return _DetectedExpenseCard(
                        draft: draft,
                        now: widget.now,
                        isBusy: isBusy,
                        onSplit: () => Navigator.of(context).pop(draft),
                        onDiscard: () => _handleDiscard(draft),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetectedExpenseCard extends StatelessWidget {
  const _DetectedExpenseCard({
    required this.draft,
    required this.isBusy,
    required this.onSplit,
    required this.onDiscard,
    this.now,
  });

  final DetectedExpenseDraft draft;
  final DateTime? now;
  final bool isBusy;
  final VoidCallback onSplit;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final relativeTime = SpanishFormatters.formatRelativeTime(
      draft.detectedAt,
      now: now,
    );
    final sourceLabel = SpanishFormatters.expenseSourceLabel(draft.source);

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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        draft.merchant,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$sourceLabel · $relativeTime',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  draft.formattedAmount,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isBusy ? null : onDiscard,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Descartar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isBusy ? null : onSplit,
                    icon: const Icon(Icons.call_split, size: 18),
                    label: const Text('Dividir'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
