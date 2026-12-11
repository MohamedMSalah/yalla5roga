import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class OutingInfoSkeleton extends StatelessWidget {
  const OutingInfoSkeleton({super.key, this.cover});
  final Widget? cover;

  @override
  Widget build(BuildContext context) => AppShimmer(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 3,
          child: cover ?? const ShimmerBone(radius: 18),
        ),
        const SizedBox(height: 12),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: ShimmerLine(width: 172, height: 28),
        ),
        const SizedBox(height: 8),
        const ShimmerBone(height: 51, radius: 14),
        for (final height in const [168.0, 100.0, 94.0, 76.0, 68.0]) ...[
          const SizedBox(height: 12),
          ShimmerBone(height: height, radius: 16),
        ],
      ],
    ),
  );
}
