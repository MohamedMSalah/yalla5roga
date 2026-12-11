import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class PlaceDetailsSkeleton extends StatelessWidget {
  const PlaceDetailsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => AppShimmer(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBone(
            width: MediaQuery.sizeOf(context).width,
            height: MediaQuery.sizeOf(context).height * .38,
            radius: AppRadii.card,
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 70,
                  child: Row(
                    children: [
                      for (var index = 0; index < 4; index++) ...[
                        const ShimmerBone(width: 62, height: 62),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                const ShimmerLine(width: 220, height: 26),
                const SizedBox(height: AppSpacing.md),
                const ShimmerLine(width: 160),
                const SizedBox(height: AppSpacing.xl),
                const ShimmerBone(height: 54),
                const SizedBox(height: AppSpacing.xl),
                const ShimmerLine(width: 200),
                const SizedBox(height: AppSpacing.md),
                const ShimmerLine(width: 250),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
