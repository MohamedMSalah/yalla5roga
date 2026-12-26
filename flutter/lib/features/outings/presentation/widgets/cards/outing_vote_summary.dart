import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../../domain/entities/outing.dart';
import '../../providers/outings_provider.dart';
import '../vote_countdown_text.dart';

class OutingVoteSummary extends StatelessWidget {
  const OutingVoteSummary({super.key, required this.outing});
  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final id = outing.id;
    final l = context.l10n;
    final store = context.read<OutingsProvider?>();
    final (deadline, closed, counts, voted) = context.select(
      (OutingsProvider? p) => (
        p?.voteDeadlineFor(outing) ?? outing.voteEndsAt,
        p != null && (p.isVoteFinalized(id) || p.isVoteExpired(id)),
        p?.voteParticipationFor(id),
        p?.hasVoted(id) ?? false,
      ),
    );
    final choices = context.select((OutingsProvider? p) {
      if (p == null) return '';
      final selected = p.voteIndexesFor(id);
      return p
          .optionsFor(id)
          .indexed
          .map((e) => selected.contains(e.$1) ? '✓ ${e.$2.label}' : e.$2.label)
          .join(' · ');
    });
    final style = context.texts.bodySmall?.copyWith(
      color: context.palette.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!closed || deadline == null)
              Text(
                closed
                    ? l.voteEnded
                    : voted
                    ? l.youVoted
                    : l.voteForOutingPlace,
                style: style,
              ),
            if (deadline != null)
              VoteCountdownText(
                endsAt: deadline,
                clock: store?.currentTime ?? DateTime.now,
                compact: true,
                isClosed: closed,
                style: style,
              ),
            if (counts != null && counts.eligible > 0)
              Text(l.votedCount(counts.voted, counts.eligible), style: style),
          ],
        ),
        if (choices.isNotEmpty)
          Text(
            choices,
            style: style,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        if (counts != null && counts.eligible > 0)
          LinearProgressIndicator(
            value: (counts.voted / counts.eligible).clamp(0.0, 1.0),
            minHeight: 4,
            borderRadius: BorderRadius.circular(4),
          ),
      ],
    );
  }
}
