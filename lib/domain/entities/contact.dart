import 'package:flutter/foundation.dart';

const _unset = Object();

/// Representa a una persona (contacto de la agenda o invitado manual)
/// con la que se comparten gastos en CuadraLo.
@immutable
class Contact {
  const Contact({
    required this.id,
    required this.displayName,
    this.deviceContactId,
    this.phoneNumber,
    this.isManual = false,
  });

  /// Identificador único (UUID v4).
  final String id;

  /// ID nativo de la agenda del teléfono (nulo si es contacto manual).
  final String? deviceContactId;

  /// Nombre visible del contacto real o nombre introducido manualmente.
  final String displayName;

  /// Teléfono normalizado con prefijo internacional (ej. `+34600112233`).
  final String? phoneNumber;

  /// `true` si se creó manualmente al vuelo, `false` si proviene de la agenda.
  final bool isManual;

  Contact copyWith({
    String? id,
    Object? deviceContactId = _unset,
    String? displayName,
    Object? phoneNumber = _unset,
    bool? isManual,
  }) {
    return Contact(
      id: id ?? this.id,
      deviceContactId: identical(deviceContactId, _unset)
          ? this.deviceContactId
          : deviceContactId as String?,
      displayName: displayName ?? this.displayName,
      phoneNumber: identical(phoneNumber, _unset)
          ? this.phoneNumber
          : phoneNumber as String?,
      isManual: isManual ?? this.isManual,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Contact &&
        other.id == id &&
        other.deviceContactId == deviceContactId &&
        other.displayName == displayName &&
        other.phoneNumber == phoneNumber &&
        other.isManual == isManual;
  }

  @override
  int get hashCode => Object.hash(
        id,
        deviceContactId,
        displayName,
        phoneNumber,
        isManual,
      );

  @override
  String toString() {
    return 'Contact(id: $id, deviceContactId: $deviceContactId, '
        'displayName: $displayName, phoneNumber: $phoneNumber, '
        'isManual: $isManual)';
  }
}
