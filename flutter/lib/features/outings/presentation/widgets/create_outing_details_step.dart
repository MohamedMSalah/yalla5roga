import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/create_outing_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/create_outing_basics_step.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/create_outing_step_header.dart';

class CreateOutingDetailsStep extends StatelessWidget {
  const CreateOutingDetailsStep({
    super.key,
    required this.form,
    required this.sending,
    required this.locked,
    required this.offline,
    required this.onBack,
    required this.onGuests,
    required this.onGroup,
    required this.onSchedule,
    required this.onDeadline,
    required this.onCreate,
    required this.onSaveDraft,
  });

  final CreateOutingProvider form;
  final bool sending;
  final bool locked;
  final bool offline;
  final VoidCallback onBack;
  final VoidCallback onGuests;
  final VoidCallback onGroup;
  final VoidCallback onSchedule;
  final VoidCallback onDeadline;
  final VoidCallback onCreate;
  final VoidCallback onSaveDraft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = OutingCreationStyle(context);
    return ListenableBuilder(
      listenable: form,
      builder: (context, _) {
        final validLocation = form.validateLocation(l10n) == null;
        VoidCallback? submit;
        if (validLocation && !offline && !locked && !sending) {
          if (!form.nameLocked &&
              !form.specialEvent &&
              form.nameController.text.trim().isEmpty) {
            submit = () => AppSnackBar.showError(l10n.enterOutingNameFirst);
          } else if (form.validateDetails(l10n) == null) {
            submit = onCreate;
          }
        }
        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverToBoxAdapter(
                child: ExcludeFocus(
                  excluding: locked,
                  child: AbsorbPointer(
                    absorbing: locked,
                    child: CreateOutingBasicsStep(
                      form: form,
                      onEditLocation: onBack,
                      onInviteGuests: onGuests,
                      onPickGroup: onGroup,
                      onPickSchedule: onSchedule,
                      onPickDeadline: onDeadline,
                    ),
                  ),
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (offline)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            l10n.noInternet,
                            style: TextStyle(color: style.muted),
                          ),
                        ),
                      CreationPrimaryButton(
                        label: form.isEditing
                            ? l10n.saveChanges
                            : form.specialEvent
                            ? l10n.createSpecialEvent
                            : l10n.creationSubmit,
                        icon: form.isEditing
                            ? Icons.check_rounded
                            : Icons.send_outlined,
                        loading: sending,
                        onPressed: submit,
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: style.muted,
                        ),
                        onPressed: locked ? null : onBack,
                        child: Text(l10n.back),
                      ),
                      if (!form.isEditing)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: style.muted,
                          ),
                          onPressed: locked || form.draftError(l10n) != null
                              ? null
                              : onSaveDraft,
                          child: Text(l10n.saveDraft),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
