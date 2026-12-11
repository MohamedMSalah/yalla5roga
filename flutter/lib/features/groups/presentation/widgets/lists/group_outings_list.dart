import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_shimmer.dart';
import 'package:yalla_5roga/core/widgets/section_header.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_details_empty_card.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_details_outing_card.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_upcoming_outing_card.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/active_vote_card.dart'
    as full_list;
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';

enum GroupOutingsSection { activeVotes, upcoming, history }

/// Reads the same scoped lifecycle projections for previews and full lists.
class GroupOutingsList extends StatelessWidget {
  const GroupOutingsList({
    super.key,
    required this.group,
    this.section = GroupOutingsSection.upcoming,
    this.onSeeAll,
    this.onCreate,
    this.preview = false,
  });

  final Group group;
  final GroupOutingsSection section;
  final VoidCallback? onSeeAll, onCreate;
  final bool preview;

  static const _previewSize = 2;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isVoting = section == GroupOutingsSection.activeVotes;
    final outings = context.select((OutingsProvider provider) {
      final source = switch (section) {
        GroupOutingsSection.activeVotes => provider.activeVotes,
        GroupOutingsSection.upcoming => provider.upcoming,
        GroupOutingsSection.history => provider.history,
      };
      final scoped = source.where((outing) => outing.groupId == group.id);
      return (preview ? scoped.take(_previewSize) : scoped).toList();
    });
    final (loaded, error) = context.select(
      (OutingsProvider provider) => (provider.hasLoaded, provider.errorMessage),
    );
    final title = switch (section) {
      GroupOutingsSection.activeVotes => l10n.activeVotes,
      GroupOutingsSection.upcoming => l10n.upcoming,
      GroupOutingsSection.history => l10n.outingHistory,
    };

    final showProblem = outings.isEmpty && (error != null || !loaded);
    final body = showProblem
        ? error != null
              ? AppErrorState(
                  message: error,
                  onRetry: () =>
                      context.read<OutingsProvider>().load(forceRefresh: true),
                )
              : const AppShimmer(
                  child: ShimmerBone(
                    width: double.infinity,
                    height: 80,
                    radius: AppRadii.card,
                  ),
                )
        : outings.isEmpty
        ? _emptyState(context)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm.w,
            children: [
              for (final outing in outings)
                KeyedSubtree(
                  key: ValueKey(outing.id),
                  child: _card(context, outing),
                ),
            ],
          );
    if (!preview && showProblem) return body;

    return Padding(
      padding: EdgeInsets.only(top: preview ? AppSpacing.lg.w : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs.w,
        children: [
          SectionHeader(
            title: title,
            icon: preview
                ? null
                : isVoting
                ? Icons.bolt_outlined
                : Icons.calendar_month_outlined,
            titleStyle: preview ? context.texts.headlineSmall : null,
            trailing: onSeeAll == null
                ? null
                : TextButton(
                    onPressed: onSeeAll,
                    style: TextButton.styleFrom(
                      foregroundColor: context.palette.brandStrong,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size.square(AppSizes.touchTarget),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: Text(l10n.seeAll)),
                        Icon(context.chevronForward, size: AppSizes.icon),
                      ],
                    ),
                  ),
          ),
          body,
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final l10n = context.l10n;
    if (preview) {
      return section == GroupOutingsSection.activeVotes
          ? EmptyVotesCard(onCreate: onCreate)
          : GroupOutingsEmptyCard(
              icon: Icons.event_busy_outlined,
              title: l10n.groupNoUpcomingOutings,
            );
    }
    return AppEmptyState(
      icon: Icons.event_busy_outlined,
      message: switch (section) {
        GroupOutingsSection.activeVotes => l10n.groupNoActiveVotes,
        GroupOutingsSection.upcoming => l10n.noGroupOutings,
        GroupOutingsSection.history => l10n.noOutingHistory,
      },
      compact: true,
    );
  }

  Widget _card(BuildContext context, Outing outing) {
    final l10n = context.l10n;
    switch (section) {
      case GroupOutingsSection.activeVotes:
        return preview
            ? ActiveVoteCard(outing: outing)
            : full_list.ActiveVoteCard(outing: outing);
      case GroupOutingsSection.upcoming:
        return UpcomingOutingCard(outing: outing);
      case GroupOutingsSection.history:
        final tag = HeroTags.outingCover('group-history', outing.id);
        return OutingListTile(
          title: outing.title,
          statusLabel: outing.statusLabel(l10n),
          subtitle: [
            outing.localizedWhen(l10n),
            outing.localizedPlace,
          ].where((part) => part.trim().isNotEmpty).join(' · '),
          image: outing.image,
          occasion: outing.occasion,
          heroTag: tag,
          onTap: () =>
              Get.to(() => EventPage(event: outing, coverHeroTag: tag)),
        );
    }
  }
}
