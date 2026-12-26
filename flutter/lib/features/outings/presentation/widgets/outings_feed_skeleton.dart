import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class OutingsFeedSkeleton extends StatelessWidget {
  const OutingsFeedSkeleton({super.key});
  @override
  Widget build(BuildContext context) =>
      const AppShimmer(child: ShimmerOutingList(count: 3));
}
