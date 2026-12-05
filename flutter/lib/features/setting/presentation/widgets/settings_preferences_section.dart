import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/localization/locale_provider.dart';
import 'package:yalla_5roga/features/location_privacy/presentation/pages/location_privacy_page.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';
import 'package:yalla_5roga/core/theme/theme_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/core/widgets/app_switch.dart';
import 'package:yalla_5roga/features/invitations/presentation/pages/invitations_page.dart';
import 'package:yalla_5roga/features/invitations/presentation/providers/invitations_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/outing_history_page.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/saved_outings_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/saved_outings_provider.dart';

import 'package:yalla_5roga/features/notifications/presentation/providers/notifications_provider.dart';

import 'package:yalla_5roga/core/utils/app_permissions.dart';
import 'package:yalla_5roga/features/notifications/presentation/providers/fcm_provider.dart';

import 'package:yalla_5roga/features/transportation/presentation/pages/transportation_preference_page.dart';

import 'package:yalla_5roga/features/notifications/presentation/pages/departure_reminder_settings_page.dart';

import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

class SettingsPreferencesSection extends StatefulWidget {
  const SettingsPreferencesSection({super.key});
  @override
  State<SettingsPreferencesSection> createState() =>
      _SettingsPreferencesSectionState();
}

class _SettingsPreferencesSectionState
    extends State<SettingsPreferencesSection> {
  bool _changingNotifications = false;

  Future<void> _choosePreference<T>({
    required String title,
    required T current,
    required Map<T, String> options,
    required Future<void> Function(T) save,
    required String Function(L10n) confirmation,
  }) async {
    final selection = await showDialog<MapEntry<T, String>>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final option in options.entries)
            ListTile(
              title: Text(option.value),
              selected: option.key == current,
              trailing: option.key == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    if (!mounted || selection == null || selection.key == current) return;
    await save(selection.key);
    if (mounted) AppSnackBar.show(confirmation(context.l10n));
  }

  Future<void> _setNotifications(bool value) async {
    if (_changingNotifications) return;
    setState(() => _changingNotifications = true);
    final l10n = context.l10n;
    try {
      if (value) {
        await AppPermissions.promptNotificationAccess(l10n);
        if (!mounted) return;
        if (!await AppPermissions.isNotificationGranted) {
          AppSnackBar.show(l10n.notificationAccessBody);
          return;
        }
        if (!mounted) return;
        await context.read<FcmProvider>().afterPermissionPrompt();
      }
      if (mounted) {
        await context.read<NotificationsProvider>().setPushEnabled(value);
      }
    } catch (_) {
      AppSnackBar.show(l10n.tryAgain);
    } finally {
      if (mounted) setState(() => _changingNotifications = false);
    }
  }

  Widget _buildInvitationsBadge(BuildContext context) {
    final invitations = context.watch<InvitationsProvider>();
    final count = invitations.pendingCount;
    if (count == 0) return const SettingsChevron();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Text(
        context.l10n.n(count),
        style: TextStyle(
          color: context.palette.danger,
          fontSize: 12.sp,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = context.watch<LocaleProvider>();
    final theme = context.watch<ThemeProvider>();
    final savedOutings = context.watch<SavedOutingsProvider>();
    final themes = {
      ThemeMode.system: l10n.deviceDefault,
      ThemeMode.light: l10n.lightTheme,
      ThemeMode.dark: l10n.darkTheme,
    };
    final languages = <Locale?, String>{
      null: l10n.deviceDefault,
      const Locale('en'): l10n.english,
      const Locale('ar'): l10n.arabic,
    };
    return SettingsSection(
      icon: Icons.settings_outlined,
      title: l10n.preferences,
      children: [
        SettingsTile(
          icon: Icons.bookmark_outline,
          title: l10n.mySaved,
          subtitle: savedOutings.totalCount == 0
              ? l10n.mySavedSubtitle
              : l10n.savedCount(savedOutings.totalCount),
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const SavedOutingsPage()),
        ),
        SettingsTile(
          icon: Icons.location_on_outlined,
          title: l10n.myLocations,
          subtitle: l10n.myLocationsHint,
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const MyLocationsPage()),
        ),
        SettingsTile(
          icon: Icons.location_disabled_outlined,
          title: l10n.locationPrivacyTitle,
          subtitle: l10n.locationPrivacyHint,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const LocationPrivacyPage()),
        ),
        SettingsTile(
          icon: Icons.directions_car_outlined,
          title: l10n.transportationTitle,
          subtitle: l10n.transportationDefault,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const TransportationPreferencePage()),
        ),
        SettingsTile(
          icon: Icons.alarm_outlined,
          title: l10n.departureReminders,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const DepartureReminderSettingsPage()),
        ),
        SettingsTile(
          icon: Icons.history,
          title: l10n.outingHistory,
          subtitle: l10n.outingHistoryHint,
          trailing: const SettingsChevron(),
          onTap: () => Get.to(() => const OutingHistoryPage()),
        ),
        SettingsTile(
          icon: context.palette.isDark
              ? Icons.dark_mode_outlined
              : Icons.wb_sunny_outlined,
          title: l10n.appTheme,
          subtitle: themes[theme.themeMode],
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: const SettingsChevron(),
          onTap: () => _choosePreference(
            title: l10n.appTheme,
            current: theme.themeMode,
            options: themes,
            save: theme.setThemeMode,
            confirmation: (l10n) => l10n.themeChanged,
          ),
        ),

        SettingsTile(
          icon: Icons.notifications_active_outlined,
          title: l10n.notifications,
          subtitle: l10n.votesPlansReminders,
          background: context.palette.dangerSoft,
          foreground: context.palette.danger,
          trailing: AppSwitch(
            value: context.watch<NotificationsProvider>().pushEnabled,
            onChanged:
                _changingNotifications ||
                    context.watch<NotificationsProvider>().isSavingPreferences
                ? null
                : _setNotifications,
          ),
        ),
        SettingsTile(
          icon: Icons.mail_outline,
          title: l10n.invitations,
          subtitle: l10n.invitedBy(context.l10n.appName),
          background: context.palette.brandSoft,
          foreground: context.palette.brandStrong,
          trailing: _buildInvitationsBadge(context),
          onTap: () => Get.to(() => const InvitationsPage()),
        ),
        SettingsTile(
          icon: Icons.language,
          title: l10n.appLanguage,
          subtitle: languages[locale.localeOverride],
          background: context.palette.surfaceMuted,
          foreground: context.palette.textPrimary,
          trailing: const SettingsChevron(),
          onTap: () => _choosePreference(
            title: l10n.appLanguage,
            current: locale.localeOverride,
            options: languages,
            save: locale.setLocale,
            confirmation: (l10n) => l10n.languageChanged,
          ),
        ),
      ],
    );
  }
}
