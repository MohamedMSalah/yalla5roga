import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// One reporting owner. Keep existing call sites and platform error handlers.
class CrashlyticsService {
  CrashlyticsService._();
  static final instance = CrashlyticsService._();
  static const _dsn = String.fromEnvironment('SENTRY_FLUTTER_DSN');
  static const _collect = bool.fromEnvironment(
    'FIREBASE_TELEMETRY_ENABLED',
    defaultValue: true,
  );
  static const _release = String.fromEnvironment(
    'SENTRY_RELEASE',
    defaultValue: 'flutter@1.0.0+1',
  );
  static const _env = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'development',
  );
  static const _delay = int.fromEnvironment(
    'SENTRY_DEDUP_SECONDS',
    defaultValue: 60,
  );
  final _recent = <String, DateTime>{};
  final _key = List.generate(32, (_) => Random.secure().nextInt(256));
  String? _account;
  bool _ready = false;
  bool _fallback = false;
  Future<void>? _pending;
  int _active = 0;
  int _sent = 0;

  Future<void> start() => _pending ??= _start();

  Future<void> _start() async {
    if (!_collect ||
        !RegExp(
          r'^https://[a-f0-9]+@o\d+\.ingest(?:\.[a-z]+)?\.sentry\.io/\d+$',
        ).hasMatch(_dsn)) {
      return;
    }
    try {
      final rate =
          double.tryParse(const String.fromEnvironment('SENTRY_TRACE_RATE')) ??
          (_env == 'production' ? 0.01 : 1.0);
      // Use the Flutter SDK's Dart transport. The app already owns Flutter,
      // platform and zone hooks. Avoid native disk queues and automatic capture.
      await SentryFlutter.init((o) {
        o.traceLifecycle = SentryTraceLifecycle.static;
        o.autoInitializeNativeSdk = false;
        o.enableNativeCrashHandling = false;
        o.enableAutoSessionTracking = false;
        o.enableAutoPerformanceTracing = false;
        o.transport = SentryOptions().transport;
        o.scopeObservers.clear();
        for (final processor in o.eventProcessors.toList()) {
          o.removeEventProcessor(processor);
        }
        for (final integration in o.integrations.toList()) {
          o.removeIntegration(integration);
        }
        o.dsn = _dsn;
        o.environment = _env;
        o.release = _release;
        o.maxQueueSize = 12;
        o.sendDefaultPii = false;
        o.attachStacktrace = false;
        o.sendClientReports = false;
        o.enablePrintBreadcrumbs = false;
        o.tracesSampleRate = rate.isFinite ? rate.clamp(0, 1).toDouble() : 0;
        o.beforeSendLog = (log, hint) => null;
        o.beforeSendMetric = (metric, hint) => null;
        o.beforeBreadcrumb = (crumb, hint) =>
            crumb?.category == 'api' ? crumb : null;
        o.beforeSendTransaction = (transaction, hint) =>
            transaction.transaction == 'api.request' ? transaction : null;
        o.beforeSend = (event, hint) =>
            event.tags?['issueKey'] == null ? null : event;
      });
      _ready = true;
    } catch (_) {
      /* Keep the app available offline. */
    }
  }

  Future<void> initialize() async {
    await start();
    try {
      _fallback = _collect && _dsn.isEmpty;
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
        _fallback,
      );
      if (_fallback) await FirebaseCrashlytics.instance.setUserIdentifier('');
    } catch (_) {
      _fallback = false;
    }
  }

  Future<void> setUserId(String? id) async {
    _account = id == null || id.isEmpty
        ? null
        : Hmac(
            sha256,
            _key,
          ).convert(utf8.encode(id)).toString().substring(0, 24);
  }

  ISentrySpan? beginAttempt() {
    if (!_ready) return null;
    try {
      return Sentry.startTransaction('api.request', 'http.client');
    } catch (_) {
      return null;
    }
  }

  Future<void> finishAttempt(ISentrySpan? span, String? id, int? status) async {
    if (span == null) return;
    try {
      if (id != null) span.setTag('requestId', id);
      if (status != null) span.setTag('status', status.toString());
      await Sentry.addBreadcrumb(
        Breadcrumb(
          category: 'api',
          message: 'http.complete',
          data: {'status': status, 'requestId': id},
        ),
      );
      await span.finish();
    } catch (_) {}
  }

  @visibleForTesting
  static SentryEvent sanitized(Object error, StackTrace stack, bool fatal) {
    final raw = error.runtimeType.toString();
    final type = RegExp(r'^[_a-zA-Z]{1,64}$').hasMatch(raw) ? raw : 'Exception';
    final matches = RegExp(
      r'^#\d+\s+([\w.<>$]+)\s+\((package:yalla_5roga/[\w/]+\.dart):(\d+):(\d+)\)',
      multiLine: true,
    ).allMatches(stack.toString()).take(12);
    final frames = matches
        .map(
          (m) => SentryStackFrame(
            function: m[1],
            fileName: m[2],
            lineNo: int.tryParse(m[3]!),
            colNo: int.tryParse(m[4]!),
            inApp: true,
          ),
        )
        .toList();
    final first = frames.firstOrNull;
    DebugMeta? debugMeta;
    // Dart split-debug builds expose instruction addresses instead of package frames.
    // Keep only the binary ID and frame offsets needed by the symbol server.
    if (frames.isEmpty) {
      final text = stack.toString();
      final id = RegExp(r"build_id[:=] *'([a-fA-F0-9]{32,64})'")
          .firstMatch(text)?[1];
      final base = RegExp(r'isolate_dso_base[:=] *([a-fA-F0-9]{1,16})')
          .firstMatch(text)?[1];
      if (id != null && base != null) {
        final apple =
            defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS;
        final bytes = [for (var i = 0; i < 32; i += 2) id.substring(i, i + 2)];
        final order = apple
            ? List.generate(16, (i) => i)
            : [3, 2, 1, 0, 5, 4, 7, 6, 8, 9, 10, 11, 12, 13, 14, 15];
        final uuid = [
          for (var i = 0; i < 16; i++)
            '${[4, 6, 8, 10].contains(i) ? '-' : ''}${bytes[order[i]]}',
        ].join();
        for (final match in RegExp(
          r'^\s*#\d+\s+abs\s+([a-fA-F0-9]{1,16})\b',
          multiLine: true,
        ).allMatches(text).take(24)) {
          frames.add(
            SentryStackFrame(
              instructionAddr: '0x${match[1]}',
              platform: 'native',
            ),
          );
        }
        if (frames.isNotEmpty) {
          debugMeta = DebugMeta(
            images: [
              DebugImage(
                type: apple ? 'macho' : 'elf',
                imageAddr: '0x$base',
                debugId: uuid,
                codeId: id,
                codeFile: apple ? 'App.Framework/App' : 'libapp.so',
              ),
            ],
          );
        }
      }
    }
    final feature = first?.fileName?.split('/').elementAtOrNull(2) ?? 'app';
    final key = sha256
        .convert(
          utf8.encode(
            ['flutter', type, first?.fileName, first?.function].join('|'),
          ),
        )
        .toString()
        .substring(0, 24);
    return SentryEvent(
      level: fatal ? SentryLevel.fatal : SentryLevel.error,
      tags: {
        'service': 'flutter',
        'feature': feature,
        'issueKey': key,
        'errorCode': type,
        'version': '1.0.0+1',
      },
      debugMeta: debugMeta,
      fingerprint: debugMeta == null
          ? [key]
          : ['flutter', type, '{{ default }}'],
      exceptions: [
        SentryException(
          type: type,
          value: '$feature.application_error [$type]',
          stackTrace: frames.isEmpty
              ? null
              : SentryStackTrace(frames: frames.reversed.toList()),
        ),
      ],
    );
  }

  Future<void> recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    bool fatal = false,
  }) async {
    if (!_collect || _active >= 8) return;
    _active++;
    try {
      final event = sanitized(error, stackTrace, fatal);
      final key = event.tags!['issueKey']!;
      final now = DateTime.now().toUtc();
      final previous = _recent[key];
      if (previous != null && now.difference(previous).inSeconds < _delay) {
        return;
      }
      if (_recent.length >= 128) _recent.remove(_recent.keys.first);
      _recent[key] = now;
      if (_account != null) event.user = SentryUser(id: _account);
      if (_dsn.isNotEmpty) {
        await start();
        if (_ready && _sent < 5) {
          _sent++;
          unawaited(_deliver(event));
        }
      } else if (_fallback) {
        final frames = event.exceptions!.single.stackTrace?.frames ?? [];
        final safe = frames.reversed.indexed
            .map(
              (e) =>
                  '#${e.$1} ${e.$2.function} (${e.$2.fileName}:${e.$2.lineNo}:${e.$2.colNo})',
            )
            .join('\n');
        await FirebaseCrashlytics.instance.recordError(
          event.exceptions!.single.value!,
          StackTrace.fromString(safe),
          fatal: fatal,
        );
      }
    } catch (_) {
    } finally {
      _active--;
    }
  }

  Future<void> _deliver(SentryEvent event) async {
    try {
      await Sentry.captureEvent(event);
    } catch (_) {}
  }

  Future<void> recordFlutterFatalError(FlutterErrorDetails details) =>
      recordError(
        details.exception,
        details.stack ?? StackTrace.empty,
        fatal: true,
      );
}
