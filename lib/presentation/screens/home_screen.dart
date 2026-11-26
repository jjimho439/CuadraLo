import 'package:material_ui/material_ui.dart';

import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../widgets/empty_state_view.dart';

/// Pantalla principal base de CuadraLo (Hito 1).
///
/// Recibe únicamente las interfaces abstractas de repositorio para garantizar
/// el desacoplamiento total respecto a SQLite.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.contactRepository,
    required this.expenseRepository,
  });

  final ContactRepository contactRepository;
  final ExpenseRepository expenseRepository;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('CuadraLo'),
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
