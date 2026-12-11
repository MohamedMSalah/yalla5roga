import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class OutingsFeedSkeleton extends StatelessWidget {
  const OutingsFeedSkeleton({super.key, this.section});

  final OutingsFeedSection? section;

  @override
  Widget build(BuildContext context) => AppShimmer(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (section != OutingsFeedSection.upcoming) ...[
          const ShimmerBone(width: double.infinity, height: 162, radius: 18),
          if (section == null) const SizedBox(height: 24),
        ],
        if (section != OutingsFeedSection.votes) ...[
          const ShimmerBone(width: double.infinity, height: 94, radius: 18),
          const SizedBox(height: 8),
          const ShimmerBone(width: double.infinity, height: 94, radius: 18),
        ],
      ],
    ),
  );
}

enum OutingsFeedSection { votes, upcoming }
