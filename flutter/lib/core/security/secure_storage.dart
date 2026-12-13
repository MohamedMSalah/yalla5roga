import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Only the database passphrase belongs here. Firebase manages user sessions.
class SecureStorage {
  const SecureStorage([
    this._store = const FlutterSecureStorage(
      aOptions: AndroidOptions(resetOnError: false),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  ]);
  final FlutterSecureStorage _store;
  static const _name = 'private_database.v1';

  Future<String> databaseKey({required bool exists}) async {
    final stored = await _store.read(key: _name);
    if (stored != null && RegExp(r'^[a-zA-Z0-9_-]{43}=$').hasMatch(stored)) {
      return stored;
    }
    if (exists || stored != null) {
      throw StateError('Private storage key unavailable');
    }
    final random = Random.secure();
    final key = base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
    await _store.write(key: _name, value: key);
    if (await _store.read(key: _name) != key) {
      throw StateError('Private storage unavailable');
    }
    return key;
  }
}
