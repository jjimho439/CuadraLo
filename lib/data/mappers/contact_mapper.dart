import '../../domain/entities/contact.dart';
import '../datasources/local/database_helper.dart';

/// Convierte entidades [Contact] entre el dominio y filas de SQLite.
abstract final class ContactMapper {
  static Contact fromMap(Map<String, Object?> map) {
    return Contact(
      id: map[ContactsColumns.id]! as String,
      deviceContactId: map[ContactsColumns.deviceContactId] as String?,
      displayName: map[ContactsColumns.displayName]! as String,
      phoneNumber: map[ContactsColumns.phoneNumber] as String?,
      isManual: (map[ContactsColumns.isManual]! as int) == 1,
    );
  }

  static Map<String, Object?> toMap(Contact contact) {
    return <String, Object?>{
      ContactsColumns.id: contact.id,
      ContactsColumns.deviceContactId: contact.deviceContactId,
      ContactsColumns.displayName: contact.displayName,
      ContactsColumns.phoneNumber: contact.phoneNumber,
      ContactsColumns.isManual: contact.isManual ? 1 : 0,
    };
  }
}
