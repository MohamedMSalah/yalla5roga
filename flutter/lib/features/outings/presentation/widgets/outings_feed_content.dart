import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_preview_card.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/lists/active_votes_list.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_actions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_section_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_skeleton.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_style.dart';

class OutingsFeedContent extends StatelessWidget {
  const OutingsFeedContent({
    super.key,
    required this.section,
    required this.votes,
    required this.upcoming,
    required this.status,
    required this.offline,
    required this.previewLimit,
    required this.onRetry,
    required this.onCreate,
    required this.onHistory,
    required this.onSeeAll,
    required this.onOpenVote,
    required this.onOpenUpcoming,
  });

  final OutingsFeedSection? section;
  final List<Outing> votes;
  final List<Outing> upcoming;
  final ({bool loaded, String? error}) status;
  final bool offline;
  final int previewLimit;
  final VoidCallback onRetry;
  final VoidCallback onCreate;
  final VoidCallback onHistory;
  final ValueChanged<OutingsFeedSection> onSeeAll;
  final ValueChanged<Outing> onOpenVote;
  final void Function(Outing, String?) onOpenUpcoming;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isPreview = section == null;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return OutingsBackground(
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OutingsStyle.gutter,
              ),
              child: CustomScrollView(
                key: PageStorageKey(section ?? 'outings-feed'),
                slivers: [
                  if (isPreview)
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 6),
                          const OutingsHeader(),
                          const SizedBox(height: 7),
                          OutingsFeedActions(
                            onCreate: onCreate,
                            onHistory: onHistory,
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      child: AppPageBar(
                        title: section == OutingsFeedSection.votes
                            ? l10n.activeVotes
                            : l10n.upcoming,
                      ),
                    ),
                  if (offline)
                    const SliverPadding(
                      padding: EdgeInsets.only(bottom: 10),
                      sliver: SliverToBoxAdapter(
                        child: AppOfflineIndicator(isOffline: true),
                      ),
                    ),
                  if (status.error case final error?)
                    SliverToBoxAdapter(
                      child: AppErrorState(message: error, onRetry: onRetry),
                    ),
                  if (votes.isEmpty && upcoming.isEmpty)
                    SliverToBoxAdapter(
                      child: status.error != null
                          ? const SizedBox.shrink()
                          : !status.loaded
                          ? OutingsFeedSkeleton(section: section)
                          : AppEmptyState(
                              icon: Icons.event_outlined,
                              message: switch (section) {
                                OutingsFeedSection.votes => l10n.noActiveVotes,
                                OutingsFeedSection.upcoming =>
                                  l10n.noUpcomingOutings,
                                null => l10n.noActiveOrUpcomingOutings,
                              },
                              compact: true,
                            ),
                    ),
                  if (votes.isNotEmpty) ...[
                    if (isPreview)
                      OutingsFeedSectionHeader(
                        title: l10n.activeVotes,
                        icon: Icons.bolt_outlined,
                        label: l10n.seeAllOutings(votes.length),
                        onAction: () => onSeeAll(OutingsFeedSection.votes),
                      ),
                    ActiveVotesList(
                      items: votes,
                      onOpen: onOpenVote,
                      limit: isPreview ? previewLimit : null,
                    ),
                  ],
                  if (upcoming.isNotEmpty) ...[
                    if (isPreview) ...[
                      if (votes.isNotEmpty)
                        const SliverToBoxAdapter(child: SizedBox(height: 20)),
                      OutingsFeedSectionHeader(
                        title: l10n.upcoming,
                        icon: Icons.calendar_month_outlined,
                        label: l10n.seeAllOutings(upcoming.length),
                        onAction: () => onSeeAll(OutingsFeedSection.upcoming),
                      ),
                    ],
                    SliverList.builder(
                      itemCount: isPreview
                          ? upcoming.length.clamp(0, previewLimit)
                          : upcoming.length,
                      itemBuilder: (context, index) {
                        final outing = upcoming[index];
                        return Padding(
                          key: ValueKey(outing.id),
                          padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
                          child: UpcomingOutingPreviewCard(
                            outing: outing,
                            heroTag: HeroTags.outingCover(
                              isPreview ? 'outings' : 'outings-upcoming',
                              outing.id,
                            ),
                            onTap: (tag) => onOpenUpcoming(outing, tag),
                          ),
                        );
                      },
                    ),
                  ],
                  SliverToBoxAdapter(child: SizedBox(height: bottomInset + 16)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
