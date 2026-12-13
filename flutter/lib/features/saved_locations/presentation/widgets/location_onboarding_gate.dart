import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/client_uuid.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/sign_out_to_login.dart';
import 'package:yalla_5roga/features/shell/presentation/pages/main_shell.dart';

import '../pages/add_edit_location_page.dart';

class LocationOnboardingGate extends StatelessWidget {
  const LocationOnboardingGate({super.key, this.newAccount = false});

  final bool newAccount;

  @override
  Widget build(BuildContext context) {
    final account = context.select((AuthProvider auth) => auth.user?.id);
    if (account == null) return const Scaffold();
    return _AccountLocationGate(
      key: ValueKey(account),
      account: account,
      newAccount: newAccount,
    );
  }
}

enum _SetupState { checking, unavailable, required, complete }

class _AccountLocationGate extends StatefulWidget {
  const _AccountLocationGate({
    super.key,
    required this.account,
    required this.newAccount,
  });

  final String account;
  final bool newAccount;

  @override
  State<_AccountLocationGate> createState() => _AccountLocationGateState();
}

class _AccountLocationGateState extends State<_AccountLocationGate> {
  _SetupState _state = _SetupState.checking;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    final completed = context
        .read<AuthProvider>()
        .user
        ?.locationOnboardingCompleted;
    if (completed == true) {
      _state = _SetupState.complete;
      return;
    }
    if (widget.newAccount && completed == false) {
      _state = _SetupState.required;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_check());
    });
  }

  Future<void> _check() async {
    final privacy = context.read<LocationPrivacyProvider>();
    final session = privacy.session;
    final profile = context.read<AuthProvider>().user;
    final profileRequiresSetup = profile?.locationOnboardingCompleted == false;
    if (_state != _SetupState.checking) {
      setState(() => _state = _SetupState.checking);
    }
    final cached = await privacy.readLocationSetupRequired();
    if (!mounted || !privacy.matchesSession(session)) return;
    // A profile restored from the prior client remains usable offline unless
    // that account already has a pending-setup marker.
    final legacySession =
        cached == null &&
        !widget.newAccount &&
        !profileRequiresSetup &&
        profile?.isLegacyLocationSetupSession == true;
    if (cached == false || legacySession) {
      setState(() => _state = _SetupState.complete);
      return;
    }

    // A prior save can commit even if its response never reached the device.
    await privacy.refreshSettings();
    if (!mounted || !privacy.matchesSession(session)) return;
    final completed = privacy.settingsReadFailure == null
        ? privacy.settings?.onboardingCompleted
        : null;
    if (completed == true) {
      _completeSetup();
      return;
    }
    final required =
        completed == false ||
        cached == true ||
        profileRequiresSetup ||
        widget.newAccount;
    setState(
      () => _state = required ? _SetupState.required : _SetupState.unavailable,
    );
    if (required) unawaited(privacy.cacheLocationSetupRequired(true));
  }

  void _completeSetup() {
    unawaited(
      context.read<LocationPrivacyProvider>().cacheLocationSetupRequired(false),
    );
    setState(() => _state = _SetupState.complete);
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    await signOutToLogin(context);
  }

  @override
  Widget build(BuildContext context) => switch (_state) {
    _SetupState.checking => const PopScope(
      canPop: false,
      child: Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      ),
    ),
    _SetupState.unavailable => PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          actions: [
            TextButton(onPressed: _signOut, child: Text(context.l10n.logOut)),
          ],
        ),
        body: AppErrorState(
          message: context.l10n.locationSetupCheckFailed,
          onRetry: _check,
        ),
      ),
    ),
    _SetupState.required => AddEditLocationPage(
      setupClientId: initialLocationClientUuid(widget.account),
      onSetupComplete: _completeSetup,
      onSignOut: _signOut,
    ),
    _SetupState.complete => const MainShell(),
  };
}
