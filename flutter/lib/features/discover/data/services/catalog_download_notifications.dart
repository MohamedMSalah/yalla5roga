import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:yalla_5roga/features/discover/domain/repositories/discover_repository.dart';

enum CatalogNotificationAction { pause, resume, retry, open, backgroundExpired }

class CatalogNotificationUpdate {
  const CatalogNotificationUpdate({
    required this.title,
    required this.body,
    required this.openLabel,
    required this.ongoing,
    required this.phase,
    this.actionLabel,
    this.action,
    this.percent,
    this.percentLabel,
    this.keepRunning = false,
    this.announceOnIos = false,
    this.extendIosExecution = false,
  });

  final String title;
  final String body;
  final String openLabel;
  final bool ongoing;
  final CatalogInstallationPhase phase;
  final String? actionLabel;
  final CatalogNotificationAction? action;
  final int? percent;
  final String? percentLabel;
  final bool keepRunning;
  final bool announceOnIos;
  final bool extendIosExecution;

  String get _state => switch (phase) {
    CatalogInstallationPhase.downloading ||
    CatalogInstallationPhase.resumed => 'download',
    CatalogInstallationPhase.waiting ||
    CatalogInstallationPhase.paused => 'paused',
    CatalogInstallationPhase.failed ||
    CatalogInstallationPhase.insufficientStorage => 'error',
    CatalogInstallationPhase.ready => 'completed',
    _ => 'sync',
  };

  Map<String, Object?> get _parameters => {
    'title': title,
    'state': _state,
    'body': body,
    'openLabel': openLabel,
    'ongoing': ongoing,
    'actionLabel': actionLabel,
    'action': action?.name,
    'percent': percent?.clamp(0, 100),
    'percentLabel': percentLabel,
    'keepRunning': keepRunning,
    'announceOnIos': announceOnIos,
    'extendIosExecution': extendIosExecution,
  };
}

/// Presents the catalog coordinator's current state. The platform owns only
/// notification presentation and its operating system execution allowance.
class CatalogDownloadNotifications {
  CatalogDownloadNotifications({
    required this.onAction,
    MethodChannel? channel,
    this.progressInterval = const Duration(seconds: 1),
  }) : _channel = channel ?? _systemChannel,
       _supported =
           channel != null ||
           (!kIsWeb &&
               (defaultTargetPlatform == TargetPlatform.android ||
                   defaultTargetPlatform == TargetPlatform.iOS));

  static const _systemChannel = MethodChannel(
    'yalla5roga/catalog_notifications',
  );

  final FutureOr<void> Function(CatalogNotificationAction) onAction;
  final Duration progressInterval;
  final MethodChannel _channel;
  final bool _supported;
  final _sinceLastUpdate = Stopwatch();
  Future<void> _updates = Future<void>.value();
  Future<void> _actions = Future<void>.value();
  CatalogNotificationUpdate? _last;
  bool _initialized = false;
  bool _disposed = false;

  Future<void> initialize() async {
    if (!_supported || _initialized || _disposed) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'action') await _receive(call.arguments);
    });
    try {
      final actions = await _channel.invokeListMethod<String>('takeActions');
      for (final action in actions ?? const <String>[]) {
        await _receive(action);
      }
    } on PlatformException {
      // In-app progress is independent of system notification availability.
    } on MissingPluginException {
      // A native channel is not available in older builds or host tests.
    }
  }

  Future<void> _receive(Object? value) {
    if (_disposed) return Future<void>.value();
    for (final action in CatalogNotificationAction.values) {
      if (action.name == value) {
        return _actions = _actions.then((_) async {
          if (_disposed) return;
          try {
            await onAction(action);
          } catch (error) {
            if (kDebugMode) {
              debugPrint(
                'Catalog notification action failed (${error.runtimeType})',
              );
            }
          }
        });
      }
    }
    return Future<void>.value();
  }

  Future<void> update(CatalogNotificationUpdate update) {
    if (!_supported || _disposed) return Future<void>.value();
    final last = _last;
    if (last != null &&
        update.title == last.title &&
        update._state == last._state &&
        update.actionLabel == last.actionLabel &&
        update.openLabel == last.openLabel &&
        update.action == last.action &&
        update.ongoing == last.ongoing &&
        update.keepRunning == last.keepRunning &&
        update.announceOnIos == last.announceOnIos &&
        update.extendIosExecution == last.extendIosExecution &&
        (update.body == last.body && update.percent == last.percent ||
            update._state == 'download' &&
                update.percent != 100 &&
                _sinceLastUpdate.elapsed < progressInterval)) {
      return _updates;
    }
    _last = update;
    _sinceLastUpdate
      ..reset()
      ..start();
    return _post('update', update._parameters);
  }

  Future<void> clear() {
    _last = null;
    return _post('clear');
  }

  Future<void> requestPermission() => _post('requestPermission');

  Future<void> _post(String method, [Object? arguments]) {
    if (!_supported || _disposed) return Future<void>.value();
    return _updates = _updates.then((_) async {
      try {
        await _channel.invokeMethod<void>(method, arguments);
      } on PlatformException {
        // A permission or execution denial must not fail the installation.
      } on MissingPluginException {
        // In-app progress remains available.
      }
    });
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_supported && _initialized) _channel.setMethodCallHandler(null);
    await _updates;
  }
}
