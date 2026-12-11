import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class LocationPrivacySkeleton extends StatelessWidget {
  const LocationPrivacySkeleton({super.key});

  @override
  Widget build(BuildContext context) => const AppShimmer(
    child: ShimmerBone(width: double.infinity, height: 68, radius: 16),
  );
}
