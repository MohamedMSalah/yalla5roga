import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';

import '../providers/location_privacy_provider.dart';

import 'package:yalla_5roga/features/location_privacy/presentation/widgets/group_exclusions_list.dart';

class GroupExclusionsPage extends StatefulWidget {
  const GroupExclusionsPage({super.key});

  @override
  State<GroupExclusionsPage> createState() => _GroupExclusionsPageState();
}

class _GroupExclusionsPageState extends State<GroupExclusionsPage> {
  late final int _session;

  @override
  void initState() {
    super.initState();
    final provider = context.read<LocationPrivacyProvider>();
    _session = provider.session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && provider.matchesSession(_session)) {
        provider.refreshExclusions();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = context.watch<LocationPrivacyProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.locationExcludedGroups)),
      body: SafeArea(
        child: provider.matchesSession(_session)
            ? GroupExclusionsList(provider: provider)
            : AppEmptyState(message: l10n.dataLoadFailed),
      ),
    );
  }
}
