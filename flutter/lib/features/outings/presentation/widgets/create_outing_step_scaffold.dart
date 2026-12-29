import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/create_outing_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/create_outing_details_step.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/create_outing_location_step.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/create_outing_step_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/smart_meetup_location_source.dart';

/// Modular scaffold layout composing the 2-step Create Outing wizard.
class CreateOutingStepScaffold extends StatelessWidget {
  const CreateOutingStepScaffold({
    super.key,
    required this.form,
    required this.details,
    required this.locked,
    required this.sending,
    required this.offline,
    required this.onBack,
    required this.onInfo,
    required this.onPickMeetup,
    required this.onGuests,
    required this.onGroup,
    required this.onSchedule,
    required this.onDeadline,
    required this.onCreate,
    required this.onSaveDraft,
    required this.onNext,
  });

  final CreateOutingProvider form;
  final bool details;
  final bool locked;
  final bool sending;
  final bool offline;
  final VoidCallback onBack;
  final VoidCallback onInfo;
  final VoidCallback onPickMeetup;
  final VoidCallback onGuests;
  final VoidCallback onGroup;
  final VoidCallback onSchedule;
  final VoidCallback onDeadline;
  final VoidCallback onCreate;
  final VoidCallback onSaveDraft;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: OutingCreationStyle(context).base,
      body: OutingCreationBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutingCreationAppBar(
                      title: form.isEditing
                          ? l10n.editOuting
                          : form.specialEvent
                          ? l10n.createSpecialEvent
                          : l10n.creationTitle,
                      onBack: locked ? null : onBack,
                      onInfo: locked ? null : onInfo,
                    ),
                    if (constraints.maxHeight >= 360)
                      CreateOutingStepHeader(
                        details: details,
                        onLocation: locked ? null : onBack,
                      ),
                    if (!details)
                      ListenableBuilder(
                        listenable: form,
                        builder: (context, _) => SmartMeetupLocationSource(
                          onPick: locked || offline ? null : onPickMeetup,
                          onManual: locked || form.meetupSelection == null
                              ? null
                              : () => form.replaceMapSelection(const []),
                        ),
                      ),
                    Expanded(
                      child: details
                          ? CreateOutingDetailsStep(
                              form: form,
                              sending: sending,
                              locked: locked,
                              offline: offline,
                              onBack: onBack,
                              onGuests: onGuests,
                              onGroup: onGroup,
                              onSchedule: onSchedule,
                              onDeadline: onDeadline,
                              onCreate: onCreate,
                              onSaveDraft: onSaveDraft,
                            )
                          : CreateOutingLocationStep(
                              key: ValueKey(l10n.locale.languageCode),
                              form: form,
                              onNext: onNext,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
