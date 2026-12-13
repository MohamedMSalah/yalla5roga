import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/saved_locations/presentation/widgets/saved_locations_design.dart';

class SavedLocationEditorActions extends StatelessWidget {
  const SavedLocationEditorActions({
    super.key,
    required this.failure,
    required this.showFailure,
    required this.isEditing,
    this.completingSetup = false,
    required this.saving,
    required this.onSave,
    required this.onDelete,
    required this.onSignOut,
    required this.showSignOut,
  });

  final Failure? failure;
  final bool showFailure;
  final bool isEditing;
  final bool completingSetup;
  final bool saving;
  final VoidCallback? onSave;
  final VoidCallback? onDelete;
  final VoidCallback? onSignOut;
  final bool showSignOut;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failure case final failure? when showFailure)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(FailureMessageMapper.localize(failure, l)),
            ),
          ),
        const SizedBox(height: 16),
        SavedLocationsAction(
          label: completingSetup
              ? l.savedLocationSaveAndContinue
              : isEditing
              ? l.saveChanges
              : l.savedLocationSave,
          icon: Icons.check_rounded,
          loading: saving,
          onPressed: onSave,
        ),
        if (showSignOut)
          TextButton(
            onPressed: onSignOut,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(l.logOut),
          ),
        if (isEditing)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              minimumSize: const Size(48, 48),
            ),
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(l.savedLocationDelete),
          ),
      ],
    );
  }
}
