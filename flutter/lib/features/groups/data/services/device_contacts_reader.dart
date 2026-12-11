import 'package:flutter_contacts/flutter_contacts.dart';

import 'package:yalla_5roga/core/utils/validators.dart';

class DeviceContact {
  const DeviceContact({required this.name, required this.phone});

  final String name;
  final String phone;
}

abstract final class DeviceContactsReader {
  static Future<List<DeviceContact>> load({
    required bool allowInternational,
  }) async {
    final raw = await FlutterContacts.getAll(
      properties: {ContactProperty.phone, ContactProperty.name},
    );
    final byPhone = <String, DeviceContact>{};
    for (final contact in raw) {
      final name = (contact.displayName ?? '').trim();
      for (final phone in contact.phones) {
        final number = (phone.normalizedNumber ?? phone.number).trim();
        final normalized = Validators.normalizeGroupPhone(number);
        if (normalized == null ||
            (!allowInternational && !normalized.startsWith('+20'))) {
          continue;
        }
        byPhone.putIfAbsent(
          normalized,
          () => DeviceContact(
            name: name.isEmpty ? normalized : name,
            phone: normalized,
          ),
        );
      }
    }
    return byPhone.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
}
