import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';

enum StartupFailureKind { configuration, timeout, storage, unavailable }

class StartupShell extends StatelessWidget {
  const StartupShell({
    super.key,
    required this.failure,
    required this.onRetry,
    required this.onSplashComplete,
  });

  final StartupFailureKind? failure;
  final VoidCallback? onRetry;
  final VoidCallback onSplashComplete;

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
      home: switch (failure) {
        final failure? => _StartupFailureView(
          failure: failure,
          onRetry: onRetry,
        ),
        null => _RoutingSplash(onComplete: onSplashComplete),
      },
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

class _RoutingSplash extends StatefulWidget {
  const _RoutingSplash({required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<_RoutingSplash> createState() => _RoutingSplashState();
}

class _RoutingSplashState extends State<_RoutingSplash> {
  // The GIF stores the completed route in its nineteenth frame.
  static const _lastMotionFrame = 18;
  static const _completedRouteHold = Duration(milliseconds: 160);
  static const _maximumWait = Duration(milliseconds: 2800);

  late final Timer _deadline;
  Timer? _playback;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _deadline = Timer(_maximumWait, _complete);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduce(context)) _completeAfterFrame();
  }

  void _completeAfterFrame() {
    if (_completed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _complete();
    });
  }

  void _complete() {
    if (_completed) return;
    _completed = true;
    _deadline.cancel();
    _playback?.cancel();
    widget.onComplete();
  }

  @override
  void dispose() {
    _deadline.cancel();
    _playback?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    const fallback = Center(child: _StartupLogo());
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF160A3A),
        body: Semantics(
          label: l10n.appName,
          value: l10n.startupPreparing,
          liveRegion: true,
          child: SizedBox.expand(
            child: Image.asset(
              AssetConstants.splashRouting,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              frameBuilder: (context, child, frame, _) {
                if (frame == null) return fallback;
                if (!_completed &&
                    _playback == null &&
                    frame >= _lastMotionFrame) {
                  _playback = Timer(_completedRouteHold, _complete);
                }
                return child;
              },
              errorBuilder: (context, error, stackTrace) {
                _completeAfterFrame();
                return fallback;
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StartupLogo extends StatelessWidget {
  const _StartupLogo();

  @override
  Widget build(BuildContext context) => Container(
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
  );
}

class _StartupFailureView extends StatelessWidget {
  const _StartupFailureView({required this.failure, required this.onRetry});

  final StartupFailureKind failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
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
                  const _StartupLogo(),
                  const SizedBox(height: 24),
                  Text(
                    l10n.appName,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.startupFailedTitle,
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    switch (failure) {
                      StartupFailureKind.configuration =>
                        l10n.startupConfigFailedMessage,
                      StartupFailureKind.timeout => l10n.startupTimeoutMessage,
                      StartupFailureKind.storage => l10n.startupStorageMessage,
                      StartupFailureKind.unavailable =>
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
