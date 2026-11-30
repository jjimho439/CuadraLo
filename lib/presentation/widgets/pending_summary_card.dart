import 'package:material_ui/material_ui.dart';

import '../controllers/dashboard_controller.dart';
import '../utils/formatters.dart';

/// Tarjeta superior del dashboard con el importe total pendiente de cobro.
class PendingSummaryCard extends StatelessWidget {
  const PendingSummaryCard({
    super.key,
    required this.summary,
  });

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasPending = summary.totalPending > 0.004;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              colorScheme.primaryContainer,
              colorScheme.secondaryContainer,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  hasPending
                      ? Icons.account_balance_wallet_outlined
                      : Icons.verified_outlined,
                  size: 20,
                  color: colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Text(
                  'Total pendiente de cobro',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              SpanishFormatters.formatCurrency(summary.totalPending),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasPending
                  ? '${summary.pendingDebtorsCount} '
                      '${summary.pendingDebtorsCount == 1 ? 'persona' : 'personas'}'
                      ' · ${summary.activeExpensesCount} '
                      '${summary.activeExpensesCount == 1 ? 'gasto activo' : 'gastos activos'}'
                  : 'Todo cuadrado: no tienes cobros pendientes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onPrimaryContainer.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
