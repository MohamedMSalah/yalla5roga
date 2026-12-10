import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupDetailsActions extends StatelessWidget {
  const GroupDetailsActions({
    super.key,
    required this.onCreate,
    required this.onMeetup,
  });
  final VoidCallback onCreate, onMeetup;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.compact,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      textStyle: context.texts.labelLarge,
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.compact,
        children: [
          Expanded(
            child: FilledButton(
              style: style,
              onPressed: onCreate,
              child: _ActionLabel(
                label: context.l10n.groupCreateOutingAction,
                icon: const Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(Icons.calendar_today_outlined, size: 21),
                    Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Icon(Icons.add_rounded, size: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: FilledButton.tonal(
              style: style.copyWith(
                backgroundColor: WidgetStatePropertyAll(
                  context.palette.brandSoft,
                ),
                foregroundColor: WidgetStatePropertyAll(
                  context.palette.brandStrong,
                ),
                side: WidgetStatePropertyAll(
                  BorderSide(color: context.palette.brandSoftBorder),
                ),
              ),
              onPressed: onMeetup,
              child: _ActionLabel(
                label: context.l10n.smartMeetupSmartSearch,
                icon: const Icon(Icons.location_searching_rounded, size: 21),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel({required this.label, required this.icon});

  final String label;
  final Widget icon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: AppSpacing.xs,
    children: [
      icon,
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}
