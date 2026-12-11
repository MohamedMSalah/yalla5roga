import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';

import '../providers/transportation_preferences_provider.dart';

import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_preference_form.dart';

class TransportationPreferencePage extends StatefulWidget {
  const TransportationPreferencePage({super.key});

  @override
  State<TransportationPreferencePage> createState() =>
      _TransportationPreferencePageState();
}

class _TransportationPreferencePageState
    extends State<TransportationPreferencePage> {
  late final int _session;

  @override
  void initState() {
    super.initState();
    final provider = context.read<TransportationPreferencesProvider>();
    _session = provider.session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && provider.matchesSession(_session)) provider.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = context.watch<TransportationPreferencesProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.transportationTitle)),
      body: SafeArea(
        child: provider.matchesSession(_session)
            ? TransportationPreferenceForm(provider: provider)
            : AppEmptyState(message: l10n.dataLoadFailed),
      ),
    );
  }
}
