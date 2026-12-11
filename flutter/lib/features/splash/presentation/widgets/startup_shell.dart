import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:yalla_5roga/core/constants/asset_constants.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';
import 'package:yalla_5roga/core/widgets/loading_indicator.dart';

enum StartupFailureKind { configuration, timeout, unavailable }

class StartupShell extends StatelessWidget {
  const StartupShell({super.key, required this.failure, required this.onRetry});

  final StartupFailureKind? failure;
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

  final StartupFailureKind? failure;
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
                      switch (failure) {
                        StartupFailureKind.configuration =>
                          l10n.startupConfigFailedMessage,
                        StartupFailureKind.timeout =>
                          l10n.startupTimeoutMessage,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
