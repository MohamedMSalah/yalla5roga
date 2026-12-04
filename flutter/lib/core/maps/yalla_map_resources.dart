import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:yalla_5roga/core/maps/yalla_map_offline_file.dart';
import 'package:yalla_5roga/core/maps/yalla_offline_images.dart';
import 'package:yalla_5roga/core/network/network_info.dart';

/// Configures MapLibre's native cache for resources requested during rendering.
/// MapLibre owns the requests and cache, including any previously saved packs.
class YallaMapResources with WidgetsBindingObserver {
  YallaMapResources._();

  static final instance = YallaMapResources._();
  static const _channel = MethodChannel('yalla5roga/map_resource_cache');
  static const _cacheMib = int.fromEnvironment(
    'MAP_RUNTIME_CACHE_MIB',
    defaultValue: 50,
  );
  static const _userAgent = 'Yalla5roga/1.0 (com.example.yalla_5roga)';

  final _connection = ValueNotifier<bool?>(null);
  final _legacyStyles = <String, Future<String>>{};
  NetworkInfoImpl? _network;
  Future<void>? _configuration;
  int _connectionRevision = 0;

  ValueListenable<bool?> get connection => _connection;

  bool get _native =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void initialize(NetworkInfoImpl network) {
    if (_network != null) return;
    _network = network;
    if (_native) unawaited(YallaOfflineImages.instance.initialize());
  }

  Future<String>? prepareStyle(String style) {
    if (_network == null) return null;
    return _legacyStyles.putIfAbsent(style, () async {
      _configuration ??= _bestEffort(() => _configure(_network!));
      await _configuration!.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () {},
      );
      if (!_native || !style.startsWith('{')) return style;
      try {
        final digest = sha256.convert(utf8.encode(style)).toString();
        final legacy = await existingLegacyMapStyle(
          digest.substring(0, 16),
          style,
        );
        return legacy ?? style;
      } on Object {
        return style;
      }
    });
  }

  Future<void> _configure(NetworkInfoImpl network) async {
    // This is the sole app-lifetime subscription for native map reachability.
    // ignore: cancel_subscriptions
    network.changes.listen((online) {
      _connectionRevision++;
      _setOnline(online);
    }, onError: (Object _) {});
    WidgetsBinding.instance.addObserver(this);
    _refreshConnectivity(network);
    if (!_native) return;

    await Future.wait([
      _bestEffort(
        () => _channel.invokeMethod<void>(
          'setLimit',
          _cacheMib.clamp(0, 256) * 1024 * 1024,
        ),
      ),
      _bestEffort(() => ml.setHttpHeaders({'User-Agent': _userAgent})),
      _bestEffort(
        () => ml.setOfflineMaxConcurrentRequests(
          maxRequests: 4,
          maxRequestsPerHost: 4,
        ),
      ),
    ]);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshConnectivity(_network!);
  }

  void _refreshConnectivity(NetworkInfoImpl network) {
    final revision = ++_connectionRevision;
    unawaited(
      _bestEffort(() async {
        final online = await network.isConnected;
        if (revision == _connectionRevision) _setOnline(online);
      }),
    );
  }

  void _setOnline(bool online) {
    if (_connection.value == online) return;
    if (_android) unawaited(_bestEffort(() => ml.setOffline(!online)));
    _connection.value = online;
  }

  Future<void> _bestEffort(Future<dynamic> Function() action) async {
    try {
      await action();
    } on Object {
      // Native defaults remain available if a cache or network hook fails.
    }
  }
}
