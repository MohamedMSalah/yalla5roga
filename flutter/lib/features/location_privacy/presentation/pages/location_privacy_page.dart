import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/pages/my_locations_page.dart';

import '../../domain/entities/location_privacy_settings.dart';
import '../providers/location_privacy_provider.dart';
import '../widgets/location_usage_consent_sheet.dart';
import 'group_exclusions_page.dart';

import 'package:yalla_5roga/features/location_privacy/presentation/widgets/location_privacy_settings_list.dart';

class LocationPrivacyPage extends StatefulWidget {
  const LocationPrivacyPage({super.key});

  @override
  State<LocationPrivacyPage> createState() => _LocationPrivacyPageState();
}

class _LocationPrivacyPageState extends State<LocationPrivacyPage> {
  late final int _session;

  @override
  void initState() {
    super.initState();
    final provider = context.read<LocationPrivacyProvider>();
    _session = provider.session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && provider.matchesSession(_session)) {
        provider.ensureSettings();
        provider.ensureGroups();
      }
    });
  }

  Future<void> _setAutomaticUsage(
    LocationPrivacyProvider provider,
    LocationPrivacySettings settings,
    bool enabled,
  ) async {
    if (!enabled) {
      await provider.withdrawConsent();
      return;
    }
    final confirmed = await LocationUsageConsentSheet.show(context);
    if (mounted && confirmed == true && provider.matchesSession(_session)) {
      await provider.grantConsent(settings.requiredPolicyVersion);
    }
  }

  Future<void> _openLocations(LocationPrivacyProvider provider) async {
    await Get.to<void>(() => const MyLocationsPage());
    if (mounted && provider.matchesSession(_session)) {
      await provider.refreshSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = context.watch<LocationPrivacyProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.locationPrivacyTitle), centerTitle: true),
      body: SafeArea(
        top: false,
        child: !provider.matchesSession(_session)
            ? AppEmptyState(message: l10n.locationSetupUnavailable)
            : Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: Responsive.contentMaxWidth,
                  ),
                  child: LocationPrivacySettingsList(
                    provider: provider,
                    onAutomaticUsage: (settings, enabled) =>
                        _setAutomaticUsage(provider, settings, enabled),
                    onLocations: () => _openLocations(provider),
                    onExclusions: () =>
                        Get.to<void>(() => const GroupExclusionsPage()),
                  ),
                ),
              ),
      ),
    );
  }
}
