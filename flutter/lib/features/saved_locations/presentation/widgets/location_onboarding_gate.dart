import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/sign_out_to_login.dart';
import 'package:yalla_5roga/features/shell/presentation/pages/main_shell.dart';

import '../pages/add_edit_location_page.dart';

class LocationOnboardingGate extends StatefulWidget {
  const LocationOnboardingGate({super.key, this.newAccount = false});

  final bool newAccount;

  @override
  State<LocationOnboardingGate> createState() => _LocationOnboardingGateState();
}

class _LocationOnboardingGateState extends State<LocationOnboardingGate> {
  late bool _requiresInitialLocation = widget.newAccount;
  late bool _checkingCachedSetup = !widget.newAccount;
  bool _completed = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_checkServer());
    });
  }

  Future<void> _checkServer() async {
    final privacy = context.read<LocationPrivacyProvider>();
    final session = privacy.session;
    if (widget.newAccount) {
      await privacy.cacheLocationSetupRequired(true);
      return;
    }
    final cached = await privacy.readLocationSetupRequired();
    if (!mounted) return;
    final current = !_completed && privacy.matchesSession(session);
    setState(() {
      _checkingCachedSetup = false;
      if (current && cached == true) _requiresInitialLocation = true;
    });
    if (!current || cached == false) return;
    await privacy.ensureSettings();
    if (!mounted ||
        _completed ||
        !privacy.matchesSession(session) ||
        privacy.settingsReadFailure != null ||
        privacy.isLoadingSettings) {
      return;
    }
    final completed = privacy.settings?.onboardingCompleted;
    if (completed != null) {
      setState(() => _requiresInitialLocation = !completed);
      await privacy.cacheLocationSetupRequired(!completed);
    }
  }

  void _completeSetup() {
    unawaited(
      context.read<LocationPrivacyProvider>().cacheLocationSetupRequired(false),
    );
    setState(() => _completed = true);
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    await signOutToLogin(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingCachedSetup) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    return _requiresInitialLocation && !_completed
        ? AddEditLocationPage(
            makeDefault: true,
            onSetupComplete: _completeSetup,
            onSignOut: _signOut,
          )
        : const MainShell();
  }
}
