import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Nombres de tablas y columnas del esquema local SQLite de CuadraLo.
abstract final class DatabaseSchema {
  static const String databaseName = 'cuadralo.db';
  static const int databaseVersion = 1;

  static const String contactsTable = 'contacts';
  static const String expensesTable = 'expenses';
  static const String expenseSplitsTable = 'expense_splits';
}

abstract final class ContactsColumns {
  static const String id = 'id';
  static const String deviceContactId = 'device_contact_id';
  static const String displayName = 'display_name';
  static const String phoneNumber = 'phone_number';
  static const String isManual = 'is_manual';
}

abstract final class ExpensesColumns {
  static const String id = 'id';
  static const String merchant = 'merchant';
  static const String totalAmount = 'total_amount';
  static const String source = 'source';
  static const String paidAt = 'paid_at';
  static const String status = 'status';
}

abstract final class ExpenseSplitsColumns {
  static const String id = 'id';
  static const String expenseId = 'expense_id';
  static const String contactId = 'contact_id';
  static const String amountOwed = 'amount_owed';
  static const String status = 'status';
  static const String settledAt = 'settled_at';
  static const String paymentMethod = 'payment_method';
}

/// Gestiona la apertura, creación de esquema, claves foráneas y cierre
/// de la base de datos relacional local SQLite.
class DatabaseHelper {
  DatabaseHelper({
    this._databaseFactory,
    this._databasePath,
  });

  final DatabaseFactory? _databaseFactory;
  final String? _databasePath;

  Database? _database;

  /// Devuelve la instancia abierta de SQLite, inicializándola bajo demanda.
  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    _database = await _openDatabase();
    return _database!;
  }

  Future<Database> _openDatabase() async {
    final factory = _databaseFactory ?? databaseFactory;
    final path = _databasePath ??
        p.join(
          await factory.getDatabasesPath(),
          DatabaseSchema.databaseName,
        );

    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: DatabaseSchema.databaseVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
      ),
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE ${DatabaseSchema.contactsTable} (
        ${ContactsColumns.id} TEXT PRIMARY KEY,
        ${ContactsColumns.deviceContactId} TEXT,
        ${ContactsColumns.displayName} TEXT NOT NULL,
        ${ContactsColumns.phoneNumber} TEXT,
        ${ContactsColumns.isManual} INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseSchema.expensesTable} (
        ${ExpensesColumns.id} TEXT PRIMARY KEY,
        ${ExpensesColumns.merchant} TEXT NOT NULL,
        ${ExpensesColumns.totalAmount} REAL NOT NULL,
        ${ExpensesColumns.source} TEXT NOT NULL,
        ${ExpensesColumns.paidAt} TEXT NOT NULL,
        ${ExpensesColumns.status} TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ${DatabaseSchema.expenseSplitsTable} (
        ${ExpenseSplitsColumns.id} TEXT PRIMARY KEY,
        ${ExpenseSplitsColumns.expenseId} TEXT NOT NULL,
        ${ExpenseSplitsColumns.contactId} TEXT NOT NULL,
        ${ExpenseSplitsColumns.amountOwed} REAL NOT NULL,
        ${ExpenseSplitsColumns.status} TEXT NOT NULL,
        ${ExpenseSplitsColumns.settledAt} TEXT,
        ${ExpenseSplitsColumns.paymentMethod} TEXT,
        FOREIGN KEY (${ExpenseSplitsColumns.expenseId})
          REFERENCES ${DatabaseSchema.expensesTable} (${ExpensesColumns.id})
          ON DELETE CASCADE,
        FOREIGN KEY (${ExpenseSplitsColumns.contactId})
          REFERENCES ${DatabaseSchema.contactsTable} (${ContactsColumns.id})
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_device_id
      ON ${DatabaseSchema.contactsTable} (${ContactsColumns.deviceContactId})
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_phone_number
      ON ${DatabaseSchema.contactsTable} (${ContactsColumns.phoneNumber})
    ''');

    await db.execute('''
      CREATE INDEX idx_expenses_paid_at
      ON ${DatabaseSchema.expensesTable} (${ExpensesColumns.paidAt} DESC)
    ''');

    await db.execute('''
      CREATE INDEX idx_expense_splits_expense_id
      ON ${DatabaseSchema.expenseSplitsTable} (${ExpenseSplitsColumns.expenseId})
    ''');

    await db.execute('''
      CREATE INDEX idx_expense_splits_contact_status
      ON ${DatabaseSchema.expenseSplitsTable} (
        ${ExpenseSplitsColumns.contactId},
        ${ExpenseSplitsColumns.status}
      )
    ''');
  }

  /// Cierra la conexión activa a la base de datos.
  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
    }
    _database = null;
  }
}
