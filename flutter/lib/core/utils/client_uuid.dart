import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

String newClientUuid() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  return _formatUuid(bytes);
}

/// UUID v5 in an app-specific namespace. A restarted first-location save
/// repeats the original create key, even if the previous response was lost.
String initialLocationClientUuid(String accountId) {
  const namespace = [
    0x72,
    0x9a,
    0xac,
    0x4d,
    0xdd,
    0x36,
    0x4d,
    0x5e,
    0x88,
    0xa6,
    0x44,
    0x43,
    0xd9,
    0x34,
    0x36,
    0xce,
  ];
  final bytes = sha1
      .convert([...namespace, ...utf8.encode(accountId)])
      .bytes
      .take(16)
      .toList();
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  return _formatUuid(bytes);
}

String _formatUuid(List<int> bytes) {
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
