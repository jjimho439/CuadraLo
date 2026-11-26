import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;

import '../../domain/services/device_contacts_gateway.dart';
import '../../domain/services/phone_number_normalizer.dart';

/// Implementación de [DeviceContactsGateway] sobre el plugin `flutter_contacts`
/// con degradación controlada en escritorio o cuando se deniega el permiso.
class FlutterDeviceContactsGateway implements DeviceContactsGateway {
  const FlutterDeviceContactsGateway();

  bool get _isPlatformSupported {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  Future<DeviceContactsPermission> checkPermission() async {
    if (!_isPlatformSupported) {
      return DeviceContactsPermission.unsupported;
    }

    try {
      final status = await fc.FlutterContacts.permissions.check(
        fc.PermissionType.read,
      );
      return _mapStatus(status);
    } on MissingPluginException {
      return DeviceContactsPermission.unsupported;
    } on UnsupportedError {
      return DeviceContactsPermission.unsupported;
    } on PlatformException {
      return DeviceContactsPermission.denied;
    }
  }

  @override
  Future<DeviceContactsPermission> requestPermission() async {
    if (!_isPlatformSupported) {
      return DeviceContactsPermission.unsupported;
    }

    try {
      final status = await fc.FlutterContacts.permissions.request(
        fc.PermissionType.read,
      );
      return _mapStatus(status);
    } on MissingPluginException {
      return DeviceContactsPermission.unsupported;
    } on UnsupportedError {
      return DeviceContactsPermission.unsupported;
    } on PlatformException {
      return DeviceContactsPermission.denied;
    }
  }

  @override
  Future<List<DeviceContactCandidate>> fetchContacts() async {
    if (!_isPlatformSupported) {
      return const [];
    }

    try {
      final contacts = await fc.FlutterContacts.getAll(
        properties: {fc.ContactProperty.phone},
      );

      final result = <DeviceContactCandidate>[];
      for (final contact in contacts) {
        final id = contact.id?.trim() ?? '';
        final displayName = contact.displayName?.trim() ?? '';
        if (id.isEmpty || displayName.isEmpty) continue;

        final rawPhone =
            contact.phones.isNotEmpty ? contact.phones.first.number : null;
        final normalizedPhone = PhoneNumberNormalizer.normalize(rawPhone);

        result.add(
          DeviceContactCandidate(
            deviceContactId: id,
            displayName: displayName,
            phoneNumber: normalizedPhone,
          ),
        );
      }

      result.sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
      return result;
    } on MissingPluginException {
      return const [];
    } on UnsupportedError {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<void> openAppSettings() async {
    if (!_isPlatformSupported) return;
    try {
      await fc.FlutterContacts.permissions.openSettings();
    } on MissingPluginException {
      // Sin acción en plataformas sin soporte.
    } on UnsupportedError {
      // Sin acción en plataformas sin soporte.
    } on PlatformException {
      // Evitar propagar errores del sistema operativo a la UI.
    }
  }

  DeviceContactsPermission _mapStatus(fc.PermissionStatus status) {
    switch (status) {
      case fc.PermissionStatus.granted:
        return DeviceContactsPermission.granted;
      case fc.PermissionStatus.limited:
        return DeviceContactsPermission.limited;
      case fc.PermissionStatus.denied:
      case fc.PermissionStatus.notDetermined:
        return DeviceContactsPermission.denied;
      case fc.PermissionStatus.permanentlyDenied:
      case fc.PermissionStatus.restricted:
        return DeviceContactsPermission.permanentlyDenied;
    }
  }
}
