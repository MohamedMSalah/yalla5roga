import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:yalla_5roga/app.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/di/app_dependencies.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/monitoring/analytics_service.dart';
import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'package:yalla_5roga/core/monitoring/performance_service.dart';
import 'package:yalla_5roga/core/monitoring/startup_trace.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/loading_indicator.dart';
import 'package:yalla_5roga/features/notifications/data/services/fcm_background_handler.dart';
import 'package:yalla_5roga/firebase_options.dart';

/// Firebase is local initialization, but a damaged platform channel or plugin
/// must not hold the launch screen forever.
const _firebaseTimeout = Duration(seconds: 20);

/// Preferences, session restore and provider construction. The catalog version
/// check is already deferred, so this budget is not waiting on the database.
const _bootstrapTimeout = Duration(seconds: 30);

void main() {
  StartupTrace.start();
  StartupTrace.mark('main');
  WidgetsFlutterBinding.ensureInitialized();
  runZonedGuarded(() {
    _installErrorHandlers();
    // Render a branded startup screen before Firebase, preferences or the
    // network stack run. Configuration and plugin failures then surface as a
    // retryable screen instead of an indefinite native launch screen.
    runApp(const _BootstrapGate());
  }, _handleZoneError);
}

void _installErrorHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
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

enum _StartupFailureKind { configuration, timeout, unavailable }

class _StartupFailure {
  const _StartupFailure(this.kind);

  final _StartupFailureKind kind;
}

class _BootstrapGate extends StatefulWidget {
  const _BootstrapGate();

  @override
  State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
  AppDependencies? _dependencies;
  _StartupFailure? _failure;
  Future<void>? _crashReporting;
  bool _starting = true;
  bool _backgroundHandlerInstalled = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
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
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ).timeout(_firebaseTimeout);
      }
      StartupTrace.mark('firebase_ready');
      _crashReporting ??= _startCrashReporting();
      if (!_backgroundHandlerInstalled) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
        _backgroundHandlerInstalled = true;
      }

      final dependencies = await AppDependencies.create().timeout(
        _bootstrapTimeout,
      );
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
      _fail(attempt, error, stack, _StartupFailureKind.configuration);
    } on TimeoutException catch (error, stack) {
      _fail(attempt, error, stack, _StartupFailureKind.timeout);
    } catch (error, stack) {
      _fail(attempt, error, stack, _StartupFailureKind.unavailable);
    }
  }

  void _fail(
    int attempt,
    Object error,
    StackTrace stack,
    _StartupFailureKind kind,
  ) {
    if (!mounted || attempt != _attempt) return;
    StartupTrace.mark('bootstrap_failed');
    if (kDebugMode) {
      debugPrint('[Startup] bootstrap failed: ${error.runtimeType}: $error');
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
    return _StartupShell(
      failure: _failure,
      onRetry: _starting ? null : _bootstrap,
    );
  }
}

class _StartupShell extends StatelessWidget {
  const _StartupShell({required this.failure, required this.onRetry});

  final _StartupFailure? failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final locale = _deviceLocale();
    return MaterialApp(
      title: 'Yalla 5roga',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(locale),
      darkTheme: AppTheme.dark(locale),
      themeMode: ThemeMode.system,
      locale: locale,
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        Responsive.init(context);
        return child ?? const SizedBox.shrink();
      },
      home: _StartupView(failure: failure, onRetry: onRetry),
    );
  }
}

Locale _deviceLocale() {
  for (final locale in WidgetsBinding.instance.platformDispatcher.locales) {
    for (final supported in L10n.supportedLocales) {
      if (locale.languageCode == supported.languageCode) return supported;
    }
  }
  return const Locale('en');
}

class _StartupView extends StatelessWidget {
  const _StartupView({required this.failure, required this.onRetry});

  final _StartupFailure? failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final failure = this.failure;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 112,
                    height: 112,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Image.asset(
                      AssetConstants.logo,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    l10n.appName,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  if (failure == null) ...[
                    const SizedBox(height: 24),
                    Semantics(
                      label: l10n.startupPreparing,
                      child: const LoadingIndicator(size: 28),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.startupPreparing,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    Text(
                      l10n.startupFailedTitle,
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      switch (failure.kind) {
                        _StartupFailureKind.configuration =>
                          l10n.startupConfigFailedMessage,
                        _StartupFailureKind.timeout =>
                          l10n.startupTimeoutMessage,
                        _StartupFailureKind.unavailable =>
                          l10n.startupFailedMessage,
                      },
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    CustomButton(
                      label: l10n.retry,
                      onPressed: onRetry,
                      expand: false,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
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
