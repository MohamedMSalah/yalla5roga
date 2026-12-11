import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';

class ProfileInfoBlock extends StatelessWidget {
  const ProfileInfoBlock({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: Responsive.fontBody,
          ),
        ),
        Responsive.spaceSm.gapH,
        Text(
          body,
          style: TextStyle(
            color: context.palette.textMuted,
            fontSize: Responsive.fontSm,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}
