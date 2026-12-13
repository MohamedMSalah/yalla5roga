import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'onboarding_artwork.dart';

enum OnboardingSlide { discover, groups, meetup }

class OnboardingContent extends StatelessWidget {
  const OnboardingContent({
    super.key,
    required this.slide,
    required this.active,
  });

  final OnboardingSlide slide;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final (title, accent, body) = switch (slide) {
      OnboardingSlide.discover => (
        l.onboardingDiscover,
        l.onboardingDiscoverAccent,
        l.onboardingDiscoverBody,
      ),
      OnboardingSlide.groups => (
        l.onboardingGroups,
        l.onboardingGroupsAccent,
        l.onboardingGroupsBody,
      ),
      OnboardingSlide.meetup => (
        l.onboardingMeetup,
        l.onboardingMeetupAccent,
        l.onboardingMeetupBody,
      ),
    };
    return LayoutBuilder(
      builder: (context, limits) {
        final artHeight = (limits.maxHeight * 0.54).clamp(124.0, 280.0);
        final headline = context.texts.displaySmall?.copyWith(
          height: 1.08,
          fontWeight: FontWeight.w900,
          fontSize: limits.maxWidth < 330 ? 33 : 42,
          color: context.palette.textPrimary,
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: limits.maxHeight > 24 ? limits.maxHeight - 24 : 0,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: artHeight,
                  child: ExcludeSemantics(
                    child: OnboardingArtwork(slide: slide, active: active),
                  ),
                ),
                const SizedBox(height: 16),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$title\n'),
                      TextSpan(
                        text: accent,
                        style: TextStyle(color: context.palette.brandStrong),
                      ),
                    ],
                  ),
                  style: headline,
                ),
                const SizedBox(height: 10),
                Text(
                  body,
                  style: context.texts.bodyLarge?.copyWith(
                    color: context.palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
