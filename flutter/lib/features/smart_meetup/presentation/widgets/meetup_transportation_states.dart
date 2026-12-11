import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';

class MeetupTransportationLoadingSkeleton extends StatelessWidget {
  const MeetupTransportationLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.sm,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          context.l10n.meetupTransportationLoading,
          style: context.texts.bodySmall,
        ),
      ),
      const AppShimmer(
        child: ExcludeSemantics(
          child: Column(
            spacing: AppSpacing.xs,
            children: [
              ShimmerBone(width: double.infinity, height: 48),
              ShimmerBone(width: double.infinity, height: 48),
            ],
          ),
        ),
      ),
    ],
  );
}

class MeetupTransportationUnavailableState extends StatelessWidget {
  const MeetupTransportationUnavailableState({
    super.key,
    this.message,
    this.retry,
  });

  final String? message;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          message ?? context.l10n.meetupTransportationUnavailable,
          style: context.texts.bodySmall,
        ),
      ),
      if (retry case final action?)
        MeetupTransportationRetry(onPressed: action),
    ],
  );
}

class MeetupTransportationRetry extends StatelessWidget {
  const MeetupTransportationRetry({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(onPressed: onPressed, child: Text(context.l10n.retry)),
  );
}
