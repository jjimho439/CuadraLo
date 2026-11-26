import 'package:cuadralo/data/data.dart';
import 'package:cuadralo/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late DatabaseHelper dbHelper;
  late ContactRepository contactRepository;

  setUp(() {
    dbHelper = DatabaseHelper(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contactRepository = SqliteContactRepository(dbHelper);
  });

  tearDown(() async {
    await dbHelper.close();
  });

  test('creates, retrieves, updates and deletes contacts', () async {
    final created = await contactRepository.createContact(
      const Contact(
        id: '',
        deviceContactId: 'ios-contact-1',
        displayName: 'Carlos Ruiz',
        phoneNumber: '+34611223344',
        isManual: false,
      ),
    );

    expect(created.id, isNotEmpty);

    final byId = await contactRepository.getContactById(created.id);
    expect(byId, equals(created));

    final byDeviceId =
        await contactRepository.getContactByDeviceId('ios-contact-1');
    expect(byDeviceId, equals(created));

    final byPhone =
        await contactRepository.getContactByPhoneNumber('+34611223344');
    expect(byPhone, equals(created));

    final updated = await contactRepository.updateContact(
      created.copyWith(displayName: 'Carlos R.'),
    );
    expect(updated.displayName, 'Carlos R.');
    expect(
      (await contactRepository.getContactById(created.id))?.displayName,
      'Carlos R.',
    );

    await contactRepository.deleteContact(created.id);
    expect(await contactRepository.getContactById(created.id), isNull);
  });

  test('lists contacts alphabetically and searches by name or phone', () async {
    await contactRepository.createContact(
      const Contact(
        id: '',
        displayName: 'Zoe Martín',
        isManual: true,
      ),
    );
    await contactRepository.createContact(
      const Contact(
        id: '',
        displayName: 'Ana López',
        phoneNumber: '+34699887766',
        isManual: false,
      ),
    );

    final all = await contactRepository.getAllContacts();
    expect(all.map((c) => c.displayName).toList(), ['Ana López', 'Zoe Martín']);

    final byName = await contactRepository.searchContacts('ana');
    expect(byName, hasLength(1));
    expect(byName.first.displayName, 'Ana López');

    final byPhone = await contactRepository.searchContacts('8877');
    expect(byPhone, hasLength(1));
    expect(byPhone.first.displayName, 'Ana López');
  });

  test('throws StateError when updating a non-existent contact', () async {
    expect(
      () => contactRepository.updateContact(
        const Contact(id: 'missing-id', displayName: 'Fantasma', isManual: true),
      ),
      throwsStateError,
    );
  });
}
