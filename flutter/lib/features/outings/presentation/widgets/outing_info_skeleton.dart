import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

class OutingInfoSkeleton extends StatelessWidget {
  const OutingInfoSkeleton({super.key});

  @override
  Widget build(BuildContext context) => AppShimmer(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: const [
        ShimmerBone(height: 156, radius: OutingInfoStyle.cardRadius),
        SizedBox(height: OutingInfoStyle.sectionSpacing),
        ShimmerBone(height: 148, radius: OutingInfoStyle.cardRadius),
        SizedBox(height: OutingInfoStyle.sectionSpacing),
        ShimmerBone(height: 186, radius: OutingInfoStyle.cardRadius),
        SizedBox(height: OutingInfoStyle.sectionSpacing),
        ShimmerBone(height: 72, radius: OutingInfoStyle.cardRadius),
        SizedBox(height: OutingInfoStyle.sectionSpacing),
        ShimmerBone(height: 124, radius: OutingInfoStyle.cardRadius),
      ],
    ),
  );
}
