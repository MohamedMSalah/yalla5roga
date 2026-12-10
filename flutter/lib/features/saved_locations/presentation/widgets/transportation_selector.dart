import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/transportation/domain/entities/transportation_preference.dart';
import 'package:yalla_5roga/features/transportation/presentation/providers/transportation_preferences_provider.dart';
import 'package:yalla_5roga/features/transportation/presentation/widgets/transportation_mode_chip.dart';

import 'saved_locations_design.dart';

class TransportationSelector extends StatefulWidget {
  const TransportationSelector({super.key});

  @override
  State<TransportationSelector> createState() => _TransportationSelectorState();
}

class _TransportationSelectorState extends State<TransportationSelector> {
  static const _options = [
    TransportationMode.car,
    TransportationMode.motorcycle,
    TransportationMode.metro,
    TransportationMode.walking,
    TransportationMode.bicycle,
  ];

  TransportationMode? _requested;
  bool _expanded = false;

  Future<void> _select(TransportationMode mode) async {
    final provider = context.read<TransportationPreferencesProvider>();
    final session = provider.session;
    setState(() => _requested = mode);
    try {
      await provider.update(mode);
    } finally {
      if (mounted && provider.matchesSession(session)) {
        setState(() => _requested = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final provider = context.watch<TransportationPreferencesProvider>();
    final current =
        _requested ??
        provider.preference?.defaultMode ??
        TransportationMode.car;
    final supported = {
      for (final mode in provider.capabilities)
        if (mode.canStorePreference && mode.supportsMatrices) mode.mode,
    };
    final enabled =
        provider.preference != null &&
        !provider.isLoading &&
        !provider.isSaving &&
        _requested == null;
    final name = TransportationModeChip.label(l, current);
    final failure = provider.writeFailure ?? provider.readFailure;
    return SavedLocationsSurface(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: SavedLocationGlyph(TransportationModeChip.icon(current)),
            title: Text(l.transportationDefault),
            subtitle: Text('$name\n${l.savedLocationAutomaticallyUsed}'),
            trailing: Icon(
              _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            onTap: () => setState(() => _expanded = !_expanded),
          ),
          if (provider.pendingSynchronization)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
              child: Semantics(
                liveRegion: true,
                child: Text(l.savedLocationPending),
              ),
            ),
          if (provider.isSaving || provider.isLoading)
            const LinearProgressIndicator(),
          if (_expanded)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final mode in _options.where(supported.contains))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: SavedLocationsSurface(
                        selected: mode == current,
                        padding: EdgeInsets.zero,
                        child: Semantics(
                          selected: mode == current,
                          child: ListTile(
                            enabled: enabled,
                            leading: Icon(TransportationModeChip.icon(mode)),
                            title: Text(TransportationModeChip.label(l, mode)),
                            trailing: Icon(
                              mode == current
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                            ),
                            onTap: enabled && mode != current
                                ? () => _select(mode)
                                : null,
                          ),
                        ),
                      ),
                    ),
                  if (supported.isEmpty &&
                      !provider.isLoading &&
                      failure == null)
                    Text(l.transportationRoutingUnavailable),
                ],
              ),
            ),
          if (failure != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
              child: Semantics(
                liveRegion: true,
                child: Text(FailureMessageMapper.localize(failure, l)),
              ),
            ),
        ],
      ),
    );
  }
}
