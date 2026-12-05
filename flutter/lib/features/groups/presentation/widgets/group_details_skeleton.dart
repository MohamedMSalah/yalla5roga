import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_page_list.dart';

class GroupDetailsSkeleton extends StatelessWidget {
  const GroupDetailsSkeleton({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => GroupPageList(
    children: [
      AppShimmer(
        child: Column(
          children: [
            ShimmerBone(
              width: double.infinity,
              height: compact ? 177 : 230,
              radius: compact ? 24 : 26,
            ),
            const SizedBox(height: 14),
            if (!compact)
              const Row(
                children: [
                  Expanded(
                    child: ShimmerBone(
                      width: double.infinity,
                      height: 56,
                      radius: 18,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: ShimmerBone(
                      width: double.infinity,
                      height: 56,
                      radius: 18,
                    ),
                  ),
                ],
              )
            else
              ShimmerBone(
                width: double.infinity,
                height: compact ? 76 : 48,
                radius: compact ? 19 : 30,
              ),
            const SizedBox(height: 14),
            ShimmerBone(
              width: double.infinity,
              height: compact ? 104 : 80,
              radius: 19,
            ),
            const SizedBox(height: 14),
            const ShimmerBone(width: double.infinity, height: 124, radius: 19),
            if (compact) ...[
              const SizedBox(height: 14),
              const ShimmerBone(width: double.infinity, height: 92, radius: 19),
            ],
          ],
        ),
      ),
    ],
  );
}
