import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_card.dart';

class ProfileInfoSections extends StatelessWidget {
  const ProfileInfoSections({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) ...[Divider(height: 24.h, color: context.palette.border)],
          children[i],
        ],
      ],
    ),
  );
}
