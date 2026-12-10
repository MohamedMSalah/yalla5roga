import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/default_starting_location.dart';
import '../../domain/entities/saved_location.dart';
import '../providers/saved_locations_provider.dart';
import 'saved_locations_design.dart';

class DefaultLocationSelectionSheet extends StatefulWidget {
  const DefaultLocationSelectionSheet({
    super.key,
    required this.locations,
    required this.selected,
    required this.session,
    required this.provider,
  });

  final List<SavedLocation> locations;
  final DefaultStartingLocation? selected;
  final int session;
  final SavedLocationsProvider provider;

  static Future<bool?> show(
    BuildContext context, {
    required List<SavedLocation> locations,
    required DefaultStartingLocation? selected,
    required int session,
  }) {
    final provider = context.read<SavedLocationsProvider>();
    return showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: context.palette.surface,
      isScrollControlled: true,
      constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
      builder: (_) => DefaultLocationSelectionSheet(
        locations: locations,
        selected: selected,
        session: session,
        provider: provider,
      ),
    );
  }

  @override
  State<DefaultLocationSelectionSheet> createState() =>
      _DefaultLocationSelectionSheetState();
}

class _DefaultLocationSelectionSheetState
    extends State<DefaultLocationSelectionSheet> {
  late final _initial =
      widget.selected?.source == StartingLocationSource.savedLocation
      ? widget.selected?.referenceId
      : null;
  late String? _selected = _initial;
  bool _saving = false;
  String? _error;

  Future<void> _apply() async {
    final id = _selected;
    final provider = widget.provider;
    if (id == null ||
        id == _initial ||
        _saving ||
        !provider.matchesSession(widget.session) ||
        !provider.locations.any((location) => location.id == id))
      return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final updated = await provider.setDefault(
      StartingLocationSource.savedLocation,
      id,
    );
    if (!mounted) return;
    if (!provider.matchesSession(widget.session)) {
      Navigator.of(context).pop();
    } else if (updated) {
      Navigator.of(context).pop(true);
    } else {
      final failure = provider.writeFailure;
      setState(() {
        _saving = false;
        _error = failure == null
            ? context.l10n.dataLoadFailed
            : FailureMessageMapper.localize(failure, context.l10n);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .74,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.defaultStartingLocation, style: context.texts.titleLarge),
              const SizedBox(height: 4),
              Text(
                l.savedLocationDefaultChooseHint,
                style: context.texts.bodyMedium,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: RadioGroup<String>(
                  groupValue: _selected,
                  onChanged: (id) {
                    if (_saving) return;
                    setState(() {
                      _selected = id;
                      _error = null;
                    });
                  },
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: widget.locations.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final location = widget.locations[index];
                      return SavedLocationsSurface(
                        padding: EdgeInsets.zero,
                        selected: location.id == _selected,
                        child: RadioListTile<String>(
                          value: location.id,
                          enabled: !_saving,
                          controlAffinity: ListTileControlAffinity.trailing,
                          secondary: SavedLocationGlyph(location.type.icon),
                          title: Text(location.name),
                          subtitle: Text(
                            location.address ??
                                location.approximateArea ??
                                l.startingPointSelected,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 8),
                Semantics(liveRegion: true, child: Text(error)),
              ],
              const SizedBox(height: 12),
              SavedLocationsAction(
                label: l.savedLocationApply,
                icon: Icons.check_rounded,
                loading: _saving,
                onPressed: _saving || _selected == null || _selected == _initial
                    ? null
                    : _apply,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
