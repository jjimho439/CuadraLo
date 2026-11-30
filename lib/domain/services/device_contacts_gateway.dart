import 'package:flutter/foundation.dart';

/// Estado del permiso de lectura de la agenda del dispositivo.
enum DeviceContactsPermission {
  granted,
  limited,
  denied,
  permanentlyDenied,
  unsupported,
}

extension DeviceContactsPermissionX on DeviceContactsPermission {
  bool get canRead =>
      this == DeviceContactsPermission.granted ||
      this == DeviceContactsPermission.limited;
}

/// Representación ligera de un contacto leído de la agenda del dispositivo
/// antes de persistirse en el repositorio local de CuadraLo.
@immutable
class DeviceContactCandidate {
  const DeviceContactCandidate({
    required this.deviceContactId,
    required this.displayName,
    this.phoneNumber,
  });

  final String deviceContactId;
  final String displayName;
  final String? phoneNumber;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceContactCandidate &&
        other.deviceContactId == deviceContactId &&
        other.displayName == displayName &&
        other.phoneNumber == phoneNumber;
  }

  @override
  int get hashCode => Object.hash(deviceContactId, displayName, phoneNumber);
}

/// Contrato desacoplado para acceder a los contactos reales del dispositivo.
abstract interface class DeviceContactsGateway {
  /// Consulta el estado actual del permiso sin mostrar diálogo al usuario.
  Future<DeviceContactsPermission> checkPermission();

  /// Solicita permiso de lectura de contactos en tiempo de ejecución.
  Future<DeviceContactsPermission> requestPermission();

  /// Obtiene los contactos de la agenda del dispositivo con nombre y teléfono.
  Future<List<DeviceContactCandidate>> fetchContacts();

  /// Abre los ajustes de la aplicación para conceder permisos manualmente.
  Future<void> openAppSettings();
}
