import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/saved_locations/domain/entities/saved_location.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

class SavedLocationPrivacyOptions extends StatelessWidget {
  const SavedLocationPrivacyOptions({
    super.key,
    required this.busy,
    required this.groups,
    required this.privacy,
    required this.exactGroups,
    required this.onPrivacyChanged,
    required this.onGroupChanged,
  });

  final bool busy;
  final GroupsProvider? groups;
  final SavedLocationPrivacy privacy;
  final Set<String> exactGroups;
  final ValueChanged<SavedLocationPrivacy> onPrivacyChanged;
  final void Function(String, bool) onGroupChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SavedLocationsSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                color: context.palette.brandStrong,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.savedLocationPrivacyTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final mode in SavedLocationPrivacy.values)
                ChoiceChip(
                  avatar: Icon(mode.icon, size: 18),
                  label: Text(mode.label(l)),
                  selected: privacy == mode,
                  onSelected: busy ? null : (_) => onPrivacyChanged(mode),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            privacy.description(l),
            style: TextStyle(
              color: context.palette.textSecondary,
              fontSize: Responsive.fontSm,
            ),
          ),
          if (privacy == SavedLocationPrivacy.authorizedExact) ...[
            const SizedBox(height: 10),
            Text(
              l.savedLocationPrivacyGroups,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            if (groups?.isLoading == true && groups!.groups.isEmpty)
              const LinearProgressIndicator()
            else if ((groups?.groups.isEmpty ?? true))
              Text(
                l.savedLocationPrivacyNoGroups,
                style: TextStyle(color: context.palette.textMuted),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final group in groups!.groups)
                    FilterChip(
                      label: Text(group.name),
                      selected: exactGroups.contains(group.id),
                      onSelected: busy
                          ? null
                          : (selected) => onGroupChanged(group.id, selected),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
