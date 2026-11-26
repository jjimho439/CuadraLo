import 'package:material_ui/material_ui.dart';

import '../../domain/entities/detected_expense_draft.dart';
import '../../domain/entities/expense.dart';

/// Resultado devuelto al cerrar la hoja provisional de gasto detectado.
enum DetectedExpenseSheetAction {
  discard,
  dismiss,
}

/// Hoja modal provisional que muestra los datos precargados desde el sensor
/// nativo (comercio e importe) antes de integrar el selector completo de
/// contactos y división en el Hito 3.
class DetectedExpenseSheet extends StatelessWidget {
  const DetectedExpenseSheet({
    super.key,
    required this.draft,
  });

  final DetectedExpenseDraft draft;

  String get _sourceLabel {
    switch (draft.source) {
      case ExpenseSource.applePay:
        return 'Apple Pay';
      case ExpenseSource.androidNotification:
        return 'Notificación Android';
      case ExpenseSource.manual:
        return 'Manual';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.payments_outlined, color: colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Pago detectado',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Chip(
                  label: Text(_sourceLabel),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Comercio',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      draft.merchant,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Importe total',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      draft.formattedAmount,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'El pago se ha capturado correctamente. En el próximo hito podrás '
              'seleccionar con quién dividirlo desde aquí.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(
                      DetectedExpenseSheetAction.discard,
                    ),
                    child: const Text('Descartar gasto'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(
                      DetectedExpenseSheetAction.dismiss,
                    ),
                    child: const Text('Cerrar'),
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
