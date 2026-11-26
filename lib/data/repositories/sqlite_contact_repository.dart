import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';
import '../datasources/local/database_helper.dart';
import '../mappers/contact_mapper.dart';

/// Implementación local sobre SQLite de [ContactRepository].
class SqliteContactRepository implements ContactRepository {
  SqliteContactRepository(
    this._databaseHelper, {
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final DatabaseHelper _databaseHelper;
  final Uuid _uuid;

  @override
  Future<List<Contact>> getAllContacts() async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.contactsTable,
      orderBy: '${ContactsColumns.displayName} COLLATE NOCASE ASC',
    );
    return rows.map(ContactMapper.fromMap).toList();
  }

  @override
  Future<Contact?> getContactById(String id) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.contactsTable,
      where: '${ContactsColumns.id} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContactMapper.fromMap(rows.first);
  }

  @override
  Future<Contact?> getContactByDeviceId(String deviceContactId) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.contactsTable,
      where: '${ContactsColumns.deviceContactId} = ?',
      whereArgs: [deviceContactId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContactMapper.fromMap(rows.first);
  }

  @override
  Future<Contact?> getContactByPhoneNumber(String phoneNumber) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.contactsTable,
      where: '${ContactsColumns.phoneNumber} = ?',
      whereArgs: [phoneNumber],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContactMapper.fromMap(rows.first);
  }

  @override
  Future<List<Contact>> searchContacts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return getAllContacts();
    }

    final db = await _databaseHelper.database;
    final pattern = '%$trimmed%';
    final rows = await db.query(
      DatabaseSchema.contactsTable,
      where: '${ContactsColumns.displayName} LIKE ? COLLATE NOCASE '
          'OR ${ContactsColumns.phoneNumber} LIKE ?',
      whereArgs: [pattern, pattern],
      orderBy: '${ContactsColumns.displayName} COLLATE NOCASE ASC',
    );
    return rows.map(ContactMapper.fromMap).toList();
  }

  @override
  Future<Contact> createContact(Contact contact) async {
    final db = await _databaseHelper.database;
    final contactToPersist = contact.id.isEmpty
        ? contact.copyWith(id: _uuid.v4())
        : contact;

    await db.insert(
      DatabaseSchema.contactsTable,
      ContactMapper.toMap(contactToPersist),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return contactToPersist;
  }

  @override
  Future<Contact> updateContact(Contact contact) async {
    final db = await _databaseHelper.database;
    final updatedRows = await db.update(
      DatabaseSchema.contactsTable,
      ContactMapper.toMap(contact),
      where: '${ContactsColumns.id} = ?',
      whereArgs: [contact.id],
    );
    if (updatedRows == 0) {
      throw StateError('No existe ningún contacto con id ${contact.id}');
    }
    return contact;
  }

  @override
  Future<void> deleteContact(String id) async {
    final db = await _databaseHelper.database;
    await db.delete(
      DatabaseSchema.contactsTable,
      where: '${ContactsColumns.id} = ?',
      whereArgs: [id],
    );
  }
}
