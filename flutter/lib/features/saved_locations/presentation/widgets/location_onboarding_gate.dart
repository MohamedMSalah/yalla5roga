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
  bool _completed = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    if (widget.newAccount) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_checkServer());
    });
  }

  Future<void> _checkServer() async {
    final privacy = context.read<LocationPrivacyProvider>();
    final session = privacy.session;
    await privacy.ensureSettings();
    if (!mounted ||
        _completed ||
        !privacy.matchesSession(session) ||
        privacy.settingsReadFailure != null ||
        privacy.isLoadingSettings)
      return;
    if (privacy.settings?.onboardingCompleted == false) {
      setState(() => _requiresInitialLocation = true);
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    await signOutToLogin(context);
  }

  @override
  Widget build(BuildContext context) => _requiresInitialLocation && !_completed
      ? AddEditLocationPage(
          makeDefault: true,
          onSetupComplete: () => setState(() => _completed = true),
          onSignOut: _signOut,
        )
      : const MainShell();
}
