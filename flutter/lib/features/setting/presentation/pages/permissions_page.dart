import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/app_permissions.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';

import '../providers/access_provider.dart';
import '../widgets/settings_tile.dart';

String accessLabel(BuildContext context, PermissionStatus? status) {
  final l = context.l10n;
  return switch (status) {
    PermissionStatus.granted => l.settingsAllowed,
    PermissionStatus.limited ||
    PermissionStatus.provisional => l.settingsLimited,
    PermissionStatus.denied => l.settingsDenied,
    PermissionStatus.permanentlyDenied => l.settingsBlocked,
    PermissionStatus.restricted => l.settingsRestricted,
    null => l.settingsUnavailableStatus,
  };
}

class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key, this.notificationsOnly = false});
  final bool notificationsOnly;
  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage>
    with WidgetsBindingObserver {
  final access = AccessProvider();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    access.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(() async {
        await access.refresh();
        if (mounted &&
            access.states[Permission.notification]?.isGranted == true) {
          await context.read<FcmProvider?>()?.refreshToken();
        }
      }());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    access.dispose();
    super.dispose();
  }

  Future<void> _manage(Permission p) async {
    try {
      if (await access.manage(p) && mounted && p == Permission.notification) {
        await context.read<FcmProvider?>()?.afterPermissionPrompt();
      }
    } catch (_) {
      if (mounted) AppSnackBar.show(context.l10n.settingsUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: access,
    builder: (context, _) {
      final l = context.l10n;
      final rows = [
        (
          Permission.notification,
          Icons.notifications_outlined,
          l.settingsDevicePush,
          l.settingsPushUse,
        ),
        if (!widget.notificationsOnly) ...[
          (
            Permission.locationWhenInUse,
            Icons.location_on_outlined,
            l.settingsPermissionLocation,
            l.settingsLocationUse,
          ),
          (
            Permission.contacts,
            Icons.contacts_outlined,
            l.settingsPermissionContacts,
            l.settingsContactsUse,
          ),
        ],
      ];
      return Scaffold(
        appBar: AppPageBar(title: l.phonePermissions),
        body: SafeArea(
          child: ListView(
            padding: Responsive.pagePadding(),
            children: [
              AppCard(
                child: Column(
                  children: [
                    for (final (p, icon, title, reason) in rows) ...[
                      if (p != Permission.notification) const Divider(),
                      SettingsTile(
                        icon: icon,
                        title: title,
                        subtitle:
                            reason +
                            '\n' +
                            (access.states.containsKey(p)
                                ? accessLabel(context, access.states[p])
                                : '…'),
                        trailing: const SettingsChevron(),
                        onTap: access.busy ? null : () => _manage(p),
                      ),
                    ],
                    if (!widget.notificationsOnly) ...[
                      const Divider(),
                      SettingsTile(
                        icon: Icons.gps_fixed,
                        title: l.locationServices,
                        subtitle: access.locationEnabled == null
                            ? l.settingsUnavailableStatus
                            : access.locationEnabled!
                            ? l.settingsOn
                            : l.settingsOff,
                        trailing: const Icon(Icons.open_in_new),
                        onTap: () =>
                            AppPermissions.openSettings(l, services: true),
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.camera_alt_outlined,
                        title: l.settingsPermissionCamera,
                        subtitle: l.settingsCameraUse,
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.photo_outlined,
                        title: l.settingsPermissionPhotos,
                        subtitle: l.settingsPhotosUse,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
