import 'package:material_ui/material_ui.dart';

import 'data/datasources/local/database_helper.dart';
import 'data/repositories/sqlite_contact_repository.dart';
import 'data/repositories/sqlite_expense_repository.dart';
import 'data/services/local_notification_service.dart';
import 'presentation/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final databaseHelper = DatabaseHelper();
  final contactRepository = SqliteContactRepository(databaseHelper);
  final expenseRepository = SqliteExpenseRepository(databaseHelper);
  final notificationService = LocalNotificationService();

  await notificationService.initialize();

  runApp(
    CuadraLoApp(
      contactRepository: contactRepository,
      expenseRepository: expenseRepository,
    ),
  );
}
