import '../entities/contact.dart';

/// Contrato desacoplado para la gestión de contactos deudores.
///
/// La capa de presentación y los controladores deben depender únicamente
/// de esta interfaz para permitir intercambiar SQLite por otro adaptador
/// (p. ej., Supabase) sin modificar la UI.
abstract interface class ContactRepository {
  /// Devuelve todos los contactos ordenados alfabéticamente por nombre.
  Future<List<Contact>> getAllContacts();

  /// Busca un contacto por su identificador interno (UUID v4).
  Future<Contact?> getContactById(String id);

  /// Busca un contacto por el identificador nativo de la agenda del dispositivo.
  Future<Contact?> getContactByDeviceId(String deviceContactId);

  /// Busca un contacto por su número de teléfono normalizado.
  Future<Contact?> getContactByPhoneNumber(String phoneNumber);

  /// Filtra contactos cuyo nombre o teléfono contenga [query].
  Future<List<Contact>> searchContacts(String query);

  /// Inserta un nuevo contacto y devuelve la entidad persistida.
  Future<Contact> createContact(Contact contact);

  /// Actualiza un contacto existente y devuelve la entidad actualizada.
  Future<Contact> updateContact(Contact contact);

  /// Elimina un contacto por su [id].
  Future<void> deleteContact(String id);
}
