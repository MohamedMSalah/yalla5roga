import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_style.dart';

class OutingsFeedSectionHeader extends StatelessWidget {
  const OutingsFeedSectionHeader({
    super.key,
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final style = OutingsStyle(context);
    return SliverPadding(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 2, 4),
      sliver: SliverToBoxAdapter(
        child: SectionHeader(
          title: title,
          icon: icon,
          iconColor: style.accent,
          iconSize: 25,
          titleStyle: style.label(context, 20, weight: FontWeight.w700),
        ),
      ),
    );
  }
}
