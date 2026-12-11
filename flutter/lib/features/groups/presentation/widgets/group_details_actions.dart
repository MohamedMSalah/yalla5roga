import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupActionsRow extends StatelessWidget {
  const GroupActionsRow({
    super.key,
    required this.onCreate,
    required this.onMeetup,
  });

  final VoidCallback onCreate;
  final VoidCallback onMeetup;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm.w,
      children: [
        Expanded(child: CreateOutingButton(onPressed: onCreate)),
        Expanded(child: SmartMeetButton(onPressed: onMeetup)),
      ],
    ),
  );
}

class CreateOutingButton extends StatelessWidget {
  const CreateOutingButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _GroupActionButton(
    label: context.l10n.createOuting,
    icon: Icons.add_rounded,
    onPressed: onPressed,
  );
}

class SmartMeetButton extends StatelessWidget {
  const SmartMeetButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _GroupActionButton(
    label: context.l10n.groupSmartMeetAction,
    icon: Icons.auto_fix_high_rounded,
    onPressed: onPressed,
  );
}

class _GroupActionButton extends StatelessWidget {
  const _GroupActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(AppSizes.touchTarget),
      shape: const StadiumBorder(),
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.sm.w,
        vertical: AppSpacing.sm,
      ),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: AppSpacing.xs.w,
      children: [
        Icon(icon, size: AppSizes.icon),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );
}
