import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;

import '../../domain/settings_repository.dart';

Uint8List _compress(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException();
  final clean = img.Image.fromBytes(
    width: decoded.width,
    height: decoded.height,
    bytes: decoded.getBytes(order: img.ChannelOrder.rgb).buffer,
    numChannels: 3,
  );
  for (final q in [78, 55, 35]) {
    final jpeg = img.encodeJpg(clean, quality: q);
    if (jpeg.length <= 60000) return jpeg;
  }
  throw const FormatException();
}

class SupportProvider extends ChangeNotifier {
  SupportProvider(this.repository, this.account);
  final SettingsRepository repository;
  final String account;
  bool _alive = true;
  bool busy = false, diagnostics = false, imageError = false, failed = false;
  String category = 'general', description = '';
  Uint8List? screenshot;
  String? _id, reference;
  void _emit() {
    if (_alive) notifyListeners();
  }

  void change({
    String? topic,
    String? text,
    bool? details,
    bool remove = false,
  }) {
    if (busy) return;
    category = topic ?? category;
    description = text ?? description;
    diagnostics = details ?? diagnostics;
    if (remove) screenshot = null;
    _id = null;
    failed = false;
    imageError = false;
    _emit();
  }

  String _uuid() {
    final random = Random.secure();
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replaceAllMapped(
      RegExp('[xy]'),
      (m) => (m[0] == 'x' ? random.nextInt(16) : 8 + random.nextInt(4))
          .toRadixString(16),
    );
  }

  Future<void> attach() async {
    if (busy) return;
    busy = true;
    imageError = false;
    _emit();
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (file == null) return;
      if (await file.length() > 4000000) throw const FormatException();
      screenshot = await compute(_compress, await file.readAsBytes());
      _id = null;
    } catch (_) {
      imageError = true;
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<Map<String, String>> _details() async {
    final package = await PackageInfo.fromPlatform();
    final plugin = DeviceInfoPlugin();
    String model, os;
    if (Platform.isAndroid) {
      final info = await plugin.androidInfo;
      model = info.model;
      os = 'Android ' + info.version.release;
    } else {
      final info = await plugin.iosInfo;
      model = info.model;
      os = 'iOS ' + info.systemVersion;
    }
    return {
      'version': package.version,
      'build': package.buildNumber,
      'model': model,
      'os': os,
    };
  }

  Future<void> send() async {
    if (busy ||
        reference != null ||
        description.trim().length < 10 ||
        description.length > 2000)
      return;
    busy = true;
    failed = false;
    _emit();
    try {
      final payload = {
        'category': category,
        'description': description.trim(),
        'requestId': _id ??= _uuid(),
        if (diagnostics) 'diagnostics': await _details(),
        if (screenshot != null) 'screenshot': base64Encode(screenshot!),
      };
      if (!_alive) return;
      final result = await repository.submit(account, payload);
      result.fold(
        (_) {
          failed = true;
        },
        (value) {
          reference = value;
        },
      );
    } catch (_) {
      failed = true;
    } finally {
      busy = false;
      _emit();
    }
  }

  @override
  void dispose() {
    _alive = false;
    super.dispose();
  }
}
