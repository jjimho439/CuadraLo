import 'package:material_ui/material_ui.dart';

import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import 'screens/home_screen.dart';

/// Raíz de la interfaz de usuario de CuadraLo.
class CuadraLoApp extends StatelessWidget {
  const CuadraLoApp({
    super.key,
    required this.contactRepository,
    required this.expenseRepository,
  });

  final ContactRepository contactRepository;
  final ExpenseRepository expenseRepository;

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
      ),
    );
  }
}
