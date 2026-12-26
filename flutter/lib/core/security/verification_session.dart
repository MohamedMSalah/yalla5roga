import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yalla_5roga/core/utils/phone_number_utils.dart';

Uri? _link(Map<String, dynamic> data) {
  if (data['link'] is! String) return null;
  final url = Uri.tryParse(data['link']);
  return url != null &&
          url.scheme == 'https' &&
          url.host == 'wa.me' &&
          !url.hasPort &&
          url.userInfo.isEmpty &&
          url.path == '/201094096834' &&
          !url.hasFragment &&
          (url.queryParameters['text'] ?? '').isNotEmpty
      ? url
      : null;
}

bool validChallenge(Map<String, dynamic> data) =>
    data['id'] is String &&
    RegExp(r'^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$')
        .hasMatch(data['id']) &&
    data['credential'] is String &&
    RegExp(r'^[\w-]{43}$').hasMatch(data['credential']) &&
    data['expiresAt'] is String &&
    DateTime.tryParse(data['expiresAt']) != null &&
    _link(data) != null;
Map<String, dynamic>? restoreVerification(
  String? saved,
  String? owner,
  String phone,
  String purpose,
) {
  if (saved == null) return null;
  try {
    final data = jsonDecode(saved);
    if (data is Map<String, dynamic> &&
        validChallenge(data) &&
        data.containsKey('owner') &&
        data['owner'] == owner &&
        data['phone'] == phone &&
        (data['purpose'] ?? purpose) == purpose &&
        (purpose != 'recovery' || data['recoveryToken'] is String) &&
        DateTime.parse(data['expiresAt']).isAfter(DateTime.now())) {
      return data;
    }
  } catch (_) {
    return null;
  }
  return null;
}

Future<String?> pendingRecoveryToken(String phone, String? owner) async {
  try {
    final saved = await const FlutterSecureStorage().read(
      key: 'wa.pending.recovery',
    );
    return restoreVerification(
          saved,
          owner,
          PhoneNumberUtils.canonicalize(phone),
          'recovery',
        )?['recoveryToken']
        as String?;
  } catch (_) {
    return null;
  }
}

class VerificationSessionStore {
  const VerificationSessionStore();
  static const _storage = FlutterSecureStorage();
  Future<String?> read(String key) => _storage.read(key: key);
  Future<void> save(String key, Map<String, dynamic> data) =>
      _storage.write(key: key, value: jsonEncode(data));
  Future<void> clear(String key) => _storage.delete(key: key);
  Future<String> installation() async {
    final old = await read('wa.session');
    if (old != null && RegExp(r'^[\w-]{32,64}$').hasMatch(old)) return old;
    final random = Random.secure();
    final session = base64UrlEncode(
      List.generate(24, (_) => random.nextInt(256)),
    );
    await _storage.write(key: 'wa.session', value: session);
    return session;
  }

  Future<bool> launch(Map<String, dynamic> data, {required bool draft}) async {
    final url = _link(data);
    if (url == null) return false;
    return launchUrl(
      draft ? url : Uri.https(url.host, url.path),
      mode: LaunchMode.externalNonBrowserApplication,
    );
  }

  Future<bool> install() => launchUrl(
    Uri.https('play.google.com', '/store/apps/details', {'id': 'com.whatsapp'}),
    mode: LaunchMode.externalApplication,
  );
}
