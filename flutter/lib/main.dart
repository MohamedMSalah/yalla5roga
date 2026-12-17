import 'package:yalla_5roga/core/security/app_attestation.dart';

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yalla_5roga/app.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/core/di/app_dependencies.dart';
import 'package:yalla_5roga/core/di/startup_task.dart';
import 'package:yalla_5roga/core/monitoring/analytics_service.dart';
import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'package:yalla_5roga/core/monitoring/performance_service.dart';
import 'package:yalla_5roga/core/monitoring/startup_trace.dart';
import 'package:yalla_5roga/features/notifications/data/services/fcm_background_handler.dart';
import 'package:yalla_5roga/firebase_options.dart';
import 'package:yalla_5roga/features/splash/presentation/widgets/startup_shell.dart';

/// Firebase is local initialization, but a damaged platform channel or plugin
/// must not hold the launch screen forever.
const _firebaseTimeout = Duration(seconds: 20);

/// Preferences, session restore and provider construction. The catalog version
/// check is already deferred, so this budget is not waiting on the database.
const _bootstrapTimeout = Duration(seconds: 30);

void main() {
  StartupTrace.start();
  StartupTrace.mark('main');
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    _installErrorHandlers();
    // Render a branded startup screen before Firebase, preferences or the
    // network stack run. Configuration and plugin failures then surface as a
    // retryable screen instead of an indefinite native launch screen.
    runApp(const _BootstrapGate());
  }, _handleZoneError);
}

void _installErrorHandlers() {
  FlutterError.onError = (details) {
    if (kDebugMode) {
      debugPrint('[FlutterError] ${details.exception.runtimeType}');
    }
    unawaited(CrashlyticsService.instance.recordFlutterFatalError(details));
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(
      CrashlyticsService.instance.recordError(
        error,
        stack,
        reason: 'platform_dispatcher',
        fatal: true,
      ),
    );
    return true;
  };
}

void _handleZoneError(Object error, StackTrace stack) {
  if (kDebugMode) debugPrint('[ZonedError] ${error.runtimeType}');
  unawaited(
    CrashlyticsService.instance.recordError(
      error,
      stack,
      reason: 'runZonedGuarded',
      fatal: true,
    ),
  );
}

class _StartupFailure {
  const _StartupFailure(this.kind);

  final StartupFailureKind kind;
}

class _BootstrapGate extends StatefulWidget {
  const _BootstrapGate();

  @override
  State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
  final _splashComplete = Completer<void>();
  final _firebase = StartupTask<void>();
  final _graph = StartupTask<AppDependencies>();
  String _stage = 'configuration';
  AppDependencies? _dependencies;
  _StartupFailure? _failure;
  Future<void>? _crashReporting;
  bool _starting = true;
  bool _backgroundHandlerInstalled = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      StartupTrace.mark('splash_frame');
      _starting = false;
      unawaited(_bootstrap());
    });
  }

  void _finishSplash() {
    if (!_splashComplete.isCompleted) _splashComplete.complete();
  }

  @override
  void dispose() {
    _finishSplash();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    if (_starting || !mounted || _dependencies != null) return;
    _starting = true;
    final attempt = ++_attempt;
    if (mounted && _failure != null) {
      setState(() {
        _failure = null;
        _starting = true;
      });
    }

    try {
      if (!AppConfig.isInitialized) {
        AppConfig.initializeFromEnvironment();
      }
      await _firebase.run(() async {
        _stage = 'firebase';
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform,
          );
        }
      }, _firebaseTimeout);
      unawaited(AppAttestation.activate());
      StartupTrace.mark('firebase_ready');
      _crashReporting ??= _startCrashReporting();
      if (!_backgroundHandlerInstalled) {
        try {
          FirebaseMessaging.onBackgroundMessage(
            firebaseMessagingBackgroundHandler,
          );
          _backgroundHandlerInstalled = true;
        } catch (_) {
          StartupTrace.mark('background_messaging_unavailable');
        }
      }

      final dependencies = await _graph.run(
        () => AppDependencies.create(
          onStage: (stage) {
            _stage = stage;
            StartupTrace.mark(stage);
          },
        ),
        _bootstrapTimeout,
      );
      if (attempt == 1) await _splashComplete.future;
      if (!mounted || attempt != _attempt) return;

      final userId = dependencies.auth.user?.id;
      unawaited(
        (_crashReporting ?? Future<void>.value()).then((_) async {
          try {
            await CrashlyticsService.instance.setUserId(userId);
          } catch (_) {
            if (kDebugMode) {
              debugPrint('[Startup] Crashlytics user unavailable');
            }
          }
        }),
      );

      // Analytics and Performance are not needed to choose splash vs home.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || attempt != _attempt) return;
        StartupTrace.mark('first_frame');
        unawaited(_startMonitoring(userId));
      });

      StartupTrace.mark('run_app');
      setState(() {
        _dependencies = dependencies;
        _starting = false;
      });
    } on AppConfigException catch (error, stack) {
      _fail(attempt, error, stack, StartupFailureKind.configuration);
    } on TimeoutException catch (error, stack) {
      _fail(attempt, error, stack, StartupFailureKind.timeout);
    } catch (error, stack) {
      _fail(
        attempt,
        error,
        stack,
        _stage == 'storage'
            ? StartupFailureKind.storage
            : StartupFailureKind.unavailable,
      );
    }
  }

  void _fail(
    int attempt,
    Object error,
    StackTrace stack,
    StartupFailureKind kind,
  ) {
    if (!mounted || attempt != _attempt) return;
    StartupTrace.mark('bootstrap_failed');
    final frames = RegExp(
      r'#\d+\s+[\w.<> ]+ \(package:[\w/]+\.dart:\d+(?::\d+)?\)',
    ).allMatches(stack.toString()).take(6).map((m) => m[0]).join(' | ');
    debugPrint(
      '[Startup] failed stage=$_stage kind=${kind.name} attempt=$attempt '
      'type=${error.runtimeType} frames=$frames',
    );
    if (kDebugMode) {
      debugPrint('[Startup] bootstrap failed: ${error.runtimeType}');
    }
    setState(() {
      _failure = _StartupFailure(kind);
      _starting = false;
    });

    final reporting = _crashReporting;
    if (reporting == null) return;
    unawaited(() async {
      try {
        await reporting;
        await CrashlyticsService.instance.recordError(
          error,
          stack,
          reason: 'bootstrap_${kind.name}',
          fatal: true,
        );
      } catch (_) {
        // Reporting must never replace the retryable startup UI.
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final dependencies = _dependencies;
    if (dependencies != null) return App(deps: dependencies);
    return StartupShell(
      failure: _failure?.kind,
      onRetry: _starting ? null : _bootstrap,
      onSplashComplete: _finishSplash,
    );
  }
}

Future<void> _startCrashReporting() async {
  try {
    await CrashlyticsService.instance.initialize().timeout(
      const Duration(seconds: 5),
    );
  } catch (_) {
    if (kDebugMode) debugPrint('[Startup] Crashlytics unavailable');
  }
}

Future<void> _startMonitoring(String? userId) async {
  try {
    await Future.wait<void>([
      AnalyticsService.instance.initialize(),
      PerformanceService.instance.initialize(),
    ]);
    await AnalyticsService.instance.setUserId(userId);
  } catch (_) {
    if (kDebugMode) debugPrint('[Startup] monitoring init failed');
  }
  StartupTrace.mark('monitoring_ready');
}
