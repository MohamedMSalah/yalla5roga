import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/participant_avatar_stack.dart';
import 'package:yalla_5roga/core/widgets/planning_cover.dart';
import 'package:yalla_5roga/features/discover/presentation/providers/discover_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_surface.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

class UpcomingOutingCard extends StatelessWidget {
  const UpcomingOutingCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) => GroupSurface(
    padding: EdgeInsets.all(AppSpacing.compact.w),
    onTap: () => Get.to(() => EventPage(event: outing)),
    child: LayoutBuilder(
      builder: (context, constraints) => Row(
        spacing: AppSpacing.compact.w,
        children: [
          OutingThumbnail(
            outing: outing,
            width: (constraints.maxWidth * .27).clamp(48.0, 100.w),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xs,
              children: [
                OutingDateChip(outing: outing),
                OutingTitle(title: outing.title),
                OutingLocation(name: outing.location?.name.trim() ?? ''),
                ParticipantsAvatarStack(outing: outing),
              ],
            ),
          ),
          Icon(context.chevronForward, color: context.palette.brandStrong),
        ],
      ),
    ),
  );
}

class OutingThumbnail extends StatelessWidget {
  const OutingThumbnail({super.key, required this.outing, required this.width});

  final Outing outing;
  final double width;

  @override
  Widget build(BuildContext context) {
    final winnerImage = context.select(
      (OutingsProvider provider) =>
          provider.winningOptionFor(outing.id)?.imageUrl,
    );
    final placeId = outing.location?.placeId;
    final placeImage = placeId == null
        ? null
        : context.select(
            (DiscoverProvider provider) =>
                provider.findById(placeId)?.coverImageUrl,
          );
    final image =
        [
              winnerImage,
              placeImage,
              if (placeId != null)
                ...outing.votePlaces
                    .where((place) => place.id == placeId)
                    .map((place) => place.imageUrl),
              outing.image,
            ]
            .whereType<String>()
            .map((url) => url.trim())
            .firstWhere((url) => url.isNotEmpty, orElse: () => '');
    return PlanningCover(
      url: image,
      art: outing.occasion.coverArt,
      width: width,
      height: width * 1.14,
      radius: AppRadii.control.r,
    );
  }
}

class OutingDateChip extends StatelessWidget {
  const OutingDateChip({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final instant = outing.scheduledAt;
    final date = instant == null
        ? outing.localizedDate(l10n)
        : l10n.formatCreationDate(instant.toLocal());
    if (date.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AppPalette.actionGradient,
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.pill)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.sm.w,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            const Icon(
              Icons.event_available_outlined,
              size: 14,
              color: AppPalette.gradientText,
            ),
            Flexible(
              child: Text(
                date,
                style: context.texts.labelSmall?.copyWith(
                  color: AppPalette.gradientText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OutingTitle extends StatelessWidget {
  const OutingTitle({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: context.texts.titleMedium,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  );
}

class OutingLocation extends StatelessWidget {
  const OutingLocation({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppSpacing.xs,
    children: [
      Icon(
        Icons.location_on_rounded,
        size: 16,
        color: context.palette.brandStrong,
      ),
      Expanded(
        child: Text(
          name.isEmpty ? context.l10n.groupLocationPending : name,
          style: context.texts.bodySmall?.copyWith(
            color: context.palette.textSecondary,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

class ParticipantsAvatarStack extends StatelessWidget {
  const ParticipantsAvatarStack({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final avatars = context.select(
      (OutingsProvider provider) => provider
          .membersForOuting(outing)
          .where(
            (member) =>
                provider.attendanceFor(outing.id, member.id) ==
                AttendanceStatus.going,
          )
          .take(3)
          .map((member) => member.avatar)
          .toList(growable: false),
    );
    final going = context.select(
      (OutingsProvider provider) => provider.hasAttendanceFor(outing.id)
          ? provider.goingCountFor(outing.id)
          : outing.goingCount,
    );
    if (going == 0 && avatars.isEmpty) return const SizedBox.shrink();
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: ParticipantAvatarStack(
        urls: avatars,
        extra: (going - avatars.length).clamp(0, going),
        ring: context.palette.border,
        counterFill: context.palette.brandSoft,
        counterText: context.palette.brandStrong,
      ),
    );
  }
}
