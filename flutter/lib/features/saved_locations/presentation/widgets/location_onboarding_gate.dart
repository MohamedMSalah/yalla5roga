import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/client_uuid.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/providers/location_privacy_provider.dart';
import 'package:yalla_5roga/features/setting/presentation/widgets/sign_out_to_login.dart';
import 'package:yalla_5roga/features/shell/presentation/pages/main_shell.dart';

import '../pages/first_location_page.dart';
import '../providers/saved_locations_provider.dart';

class LocationOnboardingGate extends StatelessWidget {
  const LocationOnboardingGate({
    super.key,
    this.newAccount = false,
    @visibleForTesting this.shellBuilder,
  });

  final bool newAccount;
  final WidgetBuilder? shellBuilder;

  @override
  Widget build(BuildContext context) {
    final account = context.select((AuthProvider auth) => auth.user?.id);
    if (account == null) return const Scaffold();
    return _AccountLocationGate(
      key: ValueKey(account),
      account: account,
      newAccount: newAccount,
      shellBuilder: shellBuilder,
    );
  }
}

enum _SetupState { checking, unavailable, required, complete }

class _AccountLocationGate extends StatefulWidget {
  const _AccountLocationGate({
    super.key,
    required this.account,
    required this.newAccount,
    this.shellBuilder,
  });

  final String account;
  final bool newAccount;
  final WidgetBuilder? shellBuilder;

  @override
  State<_AccountLocationGate> createState() => _AccountLocationGateState();
}

class _AccountLocationGateState extends State<_AccountLocationGate> {
  _SetupState _state = _SetupState.checking;
  SavedLocationsProvider? _savedLocations;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _savedLocations = context.read<SavedLocationsProvider>()
      ..addListener(_onSavedLocationsChanged);
    if (widget.newAccount && !_savedLocations!.hasRemoteSnapshot) {
      _state = _SetupState.required;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          context.read<LocationPrivacyProvider>().cacheLocationSetupRequired(
            true,
          ),
        );
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_check());
    });
  }

  @override
  void dispose() {
    _savedLocations?.removeListener(_onSavedLocationsChanged);
    super.dispose();
  }

  Future<void> _check() async {
    final saved = context.read<SavedLocationsProvider>();
    final privacy = context.read<LocationPrivacyProvider>();
    final auth = context.read<AuthProvider>();
    final savedSession = saved.session;
    final privacySession = privacy.session;
    final profileRequiresSetup =
        auth.user?.locationOnboardingCompleted == false;
    if (_state != _SetupState.checking) {
      setState(() => _state = _SetupState.checking);
    }

    final cachedSetupRequired = await privacy.readLocationSetupRequired();
    if (!mounted ||
        !saved.matchesSession(savedSession) ||
        !privacy.matchesSession(privacySession)) {
      return;
    }

    await saved.refresh();
    if (!mounted ||
        !saved.matchesSession(savedSession) ||
        !privacy.matchesSession(privacySession)) {
      return;
    }

    if (saved.readFailure == null && saved.hasRemoteSnapshot) {
      if (saved.hasValidSavedLocation) {
        _completeSetup();
      } else {
        _enforceRequiredSetup();
      }
      return;
    }

    final failure = saved.readFailure;
    if (failure is NetworkFailure &&
        saved.hasValidSavedLocation &&
        !profileRequiresSetup &&
        cachedSetupRequired != true) {
      if (_state != _SetupState.complete) {
        setState(() => _state = _SetupState.complete);
      }
      return;
    }

    final knownEmpty =
        profileRequiresSetup ||
        cachedSetupRequired == true ||
        (saved.hasLoaded && !saved.hasValidSavedLocation);
    if (knownEmpty && failure is! AuthFailure && failure?.statusCode != 403) {
      _enforceRequiredSetup();
      return;
    }

    if (_state != _SetupState.unavailable) {
      setState(() => _state = _SetupState.unavailable);
    }
  }

  void _onSavedLocationsChanged() {
    if (!mounted) return;
    final saved = _savedLocations;
    if (saved == null || !saved.hasAccount) return;
    if (_state == _SetupState.complete && saved.requiresMandatorySetup) {
      _enforceRequiredSetup(popRoutes: true);
    } else if (_state == _SetupState.required &&
        saved.hasRemoteSnapshot &&
        saved.readFailure == null &&
        saved.hasValidSavedLocation) {
      _completeSetup();
    }
  }

  void _enforceRequiredSetup({bool popRoutes = false}) {
    unawaited(
      context.read<LocationPrivacyProvider>().cacheLocationSetupRequired(true),
    );
    unawaited(
      context.read<AuthProvider>().setLocationOnboardingCompleted(false),
    );
    if (_state != _SetupState.required) {
      setState(() => _state = _SetupState.required);
    }
    if (popRoutes) _popToGate();
  }

  void _completeSetup() {
    unawaited(
      context.read<LocationPrivacyProvider>().cacheLocationSetupRequired(false),
    );
    unawaited(
      context.read<AuthProvider>().setLocationOnboardingCompleted(true),
    );
    if (_state != _SetupState.complete) {
      setState(() => _state = _SetupState.complete);
    }
  }

  void _popToGate() {
    void pop() {
      if (!mounted || _state != _SetupState.required) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        Navigator.of(context)
            .popUntil((candidate) => identical(candidate, route));
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => pop());
    } else {
      pop();
    }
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
    _SetupState.required => FirstLocationPage(
      setupClientId: initialLocationClientUuid(widget.account),
      onSignOut: _signOut,
    ),
    _SetupState.complete =>
      widget.shellBuilder?.call(context) ?? const MainShell(),
  };
}
