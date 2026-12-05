import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class SmartMeetupButton extends StatelessWidget {
  const SmartMeetupButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
    icon: const Icon(Icons.route_outlined),
    label: Text(context.l10n.smartMeetup),
  );
}
