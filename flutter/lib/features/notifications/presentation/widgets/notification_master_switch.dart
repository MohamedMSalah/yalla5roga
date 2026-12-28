import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/app_permissions.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/animated_icon_switch.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

class NotificationMasterSwitch extends StatefulWidget {
  const NotificationMasterSwitch({super.key, this.onChanged});

  final ValueChanged<bool>? onChanged;

  @override
  State<NotificationMasterSwitch> createState() =>
      _NotificationMasterSwitchState();
}

class _NotificationMasterSwitchState extends State<NotificationMasterSwitch> {
  bool _busy = false;
  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final provider = context.read<NotificationsProvider>();
      await provider.setPushEnabled(value);
      if (mounted && provider.pushEnabled == value) {
        widget.onChanged?.call(value);
      }
      if (value &&
          mounted &&
          provider.pushEnabled &&
          !await AppPermissions.isNotificationGranted &&
          mounted) {
        await AppPermissions.promptNotificationAccess(context.l10n);
        if (mounted && await AppPermissions.isNotificationGranted && mounted) {
          await context.read<FcmProvider?>()?.afterPermissionPrompt();
        }
      }
    } catch (_) {
      if (mounted) AppSnackBar.show(context.l10n.tryAgain);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationsProvider>();
    final l10n = context.l10n;
    final value = !provider.hasLoaded ? null : provider.pushEnabled;
    return AnimatedIconSwitch(
      value: value,
      semanticLabel: l10n.notificationMaster,
      semanticValue: value == null ? l10n.loadingPreferences : null,
      activeIcon: Icons.notifications_active_rounded,
      inactiveIcon: Icons.notifications_off_rounded,
      onChanged: _busy || provider.isSavingPreferences || !provider.hasLoaded
          ? null
          : _toggle,
    );
  }
}
