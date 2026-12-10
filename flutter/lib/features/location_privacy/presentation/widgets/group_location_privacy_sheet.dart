import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/core/widgets/custom_button.dart';

import '../../domain/entities/location_privacy_settings.dart';
import '../providers/location_privacy_provider.dart';
import 'group_privacy_card.dart';
import 'location_privacy_option_card.dart';

class GroupLocationPrivacySheet extends StatefulWidget {
  const GroupLocationPrivacySheet._({
    required this.provider,
    required this.groupId,
  });

  final LocationPrivacyProvider provider;
  final String groupId;

  static Future<bool?> show(BuildContext context, String groupId) {
    final provider = context.read<LocationPrivacyProvider>();
    return AppBottomSheet.show<bool>(
      context: context,
      builder: (_) =>
          GroupLocationPrivacySheet._(provider: provider, groupId: groupId),
    );
  }

  @override
  State<GroupLocationPrivacySheet> createState() =>
      _GroupLocationPrivacySheetState();
}

class _GroupLocationPrivacySheetState extends State<GroupLocationPrivacySheet> {
  late final int _session;
  LocationVisibility? _selection;
  bool _changed = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _session = widget.provider.session;
  }

  void _select(LocationVisibility? value) => setState(() {
    _selection = value;
    _changed = true;
    _submitted = false;
  });

  Future<void> _apply(LocationVisibility? choice) async {
    setState(() => _submitted = true);
    final saved = await widget.provider.updateGroupPrivacy(
      widget.groupId,
      choice,
    );
    if (mounted && widget.provider.matchesSession(_session) && saved) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.provider,
    builder: (context, _) {
      final provider = widget.provider;
      final l10n = context.l10n;
      final group = provider.groupById(widget.groupId);
      final global = provider.displayVisibility;
      if (!provider.matchesSession(_session) ||
          group == null ||
          global == null) {
        return Text(l10n.locationSetupUnavailable);
      }
      final current = provider.displayGroupOverride(group);
      final selection = _changed ? _selection : current;
      final canSave =
          !provider.mutating &&
          !provider.isLoadingGroups &&
          !provider.isLoadingSettings;
      final failure = _submitted ? provider.groupsWriteFailure : null;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 34,
              height: 4,
              decoration: BoxDecoration(
                color: context.palette.textMuted.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: GroupPrivacyAvatar(imageUrl: group.imageUrl, size: 48)),
          const SizedBox(height: 8),
          Text(
            l10n.locationPrivacyForGroup(group.name),
            style: context.texts.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(l10n.locationPrivacyGroupScope, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          LocationPrivacyOptionCard(
            title: l10n.locationPrivacyUseDefault,
            description: l10n.locationPrivacyCurrentDefault(global.label(l10n)),
            icon: Icons.settings_outlined,
            selected: selection == null,
            onTap: canSave ? () => _select(null) : null,
          ),
          for (final option in LocationVisibility.values) ...[
            const SizedBox(height: 8),
            LocationPrivacyOptionCard(
              title: option.label(l10n),
              description: option.description(l10n),
              icon: option.icon,
              selected: selection == option,
              onTap: canSave ? () => _select(option) : null,
            ),
          ],
          if (provider.groupPending(group.groupId)) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(l10n.locationPrivacyPending),
            ),
          ],
          if (failure != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(FailureMessageMapper.localize(failure, l10n)),
            ),
          ],
          const SizedBox(height: 12),
          CustomButton(
            onPressed: canSave && selection != current
                ? () => _apply(selection)
                : null,
            isLoading: provider.savingGroupId == group.groupId,
            icon: Icons.check,
            label: l10n.locationPrivacyApply,
          ),
        ],
      );
    },
  );
}
