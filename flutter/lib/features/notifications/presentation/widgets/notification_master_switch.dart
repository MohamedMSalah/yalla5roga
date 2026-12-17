import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/app_permissions.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/animated_icon_switch.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

/// The master switch never shows enabled while the OS blocks notifications.
class NotificationMasterSwitch extends StatefulWidget {
  const NotificationMasterSwitch({super.key, this.onChanged});

  final ValueChanged<bool>? onChanged;

  @override
  State<NotificationMasterSwitch> createState() =>
      _NotificationMasterSwitchState();
}

class _NotificationMasterSwitchState extends State<NotificationMasterSwitch>
    with WidgetsBindingObserver {
  bool? _granted;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refreshPermission() async {
    bool granted;
    try {
      granted = await AppPermissions.isNotificationGranted;
    } catch (_) {
      granted = false;
    }
    if (mounted && _granted != granted) setState(() => _granted = granted);
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      var granted = _granted ?? await AppPermissions.isNotificationGranted;
      if (value && !granted) {
        await AppPermissions.promptNotificationAccess(l10n);
        if (!mounted) return;
        granted = await AppPermissions.isNotificationGranted;
        if (!granted) {
          AppSnackBar.show(l10n.notificationSystemDenied);
          if (mounted) setState(() => _granted = false);
          return;
        }
        if (!mounted) return;
        await context.read<FcmProvider>().afterPermissionPrompt();
      }
      if (!mounted) return;
      await context.read<NotificationsProvider>().setPushEnabled(value);
      if (mounted) {
        setState(() => _granted = granted);
        widget.onChanged?.call(value);
      }
    } catch (_) {
      if (mounted) AppSnackBar.show(l10n.tryAgain);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationsProvider>();
    final l10n = context.l10n;
    final value = !provider.hasLoaded
        ? null
        : !provider.pushEnabled
        ? false
        : _granted;
    return AnimatedIconSwitch(
      value: value,
      semanticLabel: l10n.notificationMaster,
      semanticValue: value == null ? l10n.loadingPreferences : null,
      activeIcon: Icons.notifications_active_rounded,
      inactiveIcon: Icons.notifications_off_rounded,
      onChanged: _busy || provider.isSavingPreferences || _granted == null
          ? null
          : _toggle,
    );
  }
}
