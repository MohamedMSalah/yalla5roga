import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/gradient_action_button.dart';

class GroupDetailsActions extends StatelessWidget {
  const GroupDetailsActions({
    super.key,
    required this.onCreate,
    required this.onMeetup,
  });
  final VoidCallback onCreate, onMeetup;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GradientActionButton(
            label: context.l10n.groupCreateOutingAction,
            icon: Icons.event_available_rounded,
            onTap: onCreate,
            gradient: AppPalette.actionGradient,
            highlight: const LinearGradient(
              colors: [Colors.transparent, Colors.transparent],
            ),
            borderColor: Colors.white.withValues(alpha: .12),
            textStyle: context.texts.labelLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
            height: 56,
            radius: 18,
            iconSize: 21,
            iconGap: 7,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onMeetup,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: context.palette.brandSoft,
              foregroundColor: context.palette.brandStrong,
              side: BorderSide(color: context.palette.brandSoftBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            ),
            icon: const Icon(Icons.route_rounded, size: 21),
            label: Text(context.l10n.smartMeetup, textAlign: TextAlign.center),
          ),
        ),
      ],
    ),
  );
}
