import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/core/widgets/app_offline_indicator.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/lists/active_votes_list.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_actions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_section_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_feed_skeleton.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_header.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outings_style.dart';

class OutingsFeedContent extends StatelessWidget {
  const OutingsFeedContent({
    super.key,
    required this.votes,
    required this.upcoming,
    required this.status,
    required this.offline,
    required this.onRetry,
    required this.onCreate,
    required this.onHistory,
    required this.onOpenVote,
    required this.onOpenUpcoming,
  });

  final List<Outing> votes;
  final List<Outing> upcoming;
  final ({bool loaded, String? error}) status;
  final bool offline;
  final VoidCallback onRetry;
  final VoidCallback onCreate;
  final VoidCallback onHistory;
  final ValueChanged<Outing> onOpenVote;
  final ValueChanged<Outing> onOpenUpcoming;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
                key: const PageStorageKey('outings-feed'),
                slivers: [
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
                          ? const OutingsFeedSkeleton()
                          : AppEmptyState(
                              icon: Icons.event_outlined,
                              message: l10n.noActiveOrUpcomingOutings,
                              compact: true,
                            ),
                    ),
                  if (votes.isNotEmpty) ...[
                    OutingsFeedSectionHeader(
                      title: l10n.activeVotes,
                      icon: Icons.bolt_outlined,
                    ),
                    ActiveVotesList(items: votes, onOpen: onOpenVote),
                  ],
                  if (upcoming.isNotEmpty) ...[
                    if (votes.isNotEmpty)
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    OutingsFeedSectionHeader(
                      title: l10n.upcoming,
                      icon: Icons.calendar_month_outlined,
                    ),
                    SliverList.builder(
                      itemCount: upcoming.length,
                      itemBuilder: (context, index) {
                        final outing = upcoming[index];
                        return Padding(
                          key: ValueKey(outing.id),
                          padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
                          child: OutingListTile(
                            outing: outing,
                            onTap: () => onOpenUpcoming(outing),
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
