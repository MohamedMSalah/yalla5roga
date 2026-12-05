import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class MeetupSkeleton extends StatelessWidget {
  const MeetupSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const AppShimmer(
    child: Column(
      children: [
        ShimmerBone(width: double.infinity, height: 48, radius: 12),
        SizedBox(height: 12),
        ShimmerBone(width: double.infinity, height: 84, radius: 12),
        SizedBox(height: 12),
        ShimmerBone(width: double.infinity, height: 168, radius: 12),
      ],
    ),
  );
}
