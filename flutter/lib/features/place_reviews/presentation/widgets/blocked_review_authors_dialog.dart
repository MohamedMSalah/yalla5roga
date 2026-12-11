import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/error/failure_message_mapper.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/providers/place_reviews_provider.dart';

class BlockedReviewAuthorsDialog extends StatelessWidget {
  const BlockedReviewAuthorsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PlaceReviewsProvider>();
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.placeBlockedAuthors),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final author in provider.blockedAuthors)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(author.name),
              subtitle: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: provider.mutating || provider.loadingBlocks
                      ? null
                      : () async {
                          final failure = await provider.unblock(author.id);
                          if (context.mounted && failure != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  FailureMessageMapper.localize(failure, l10n),
                                ),
                              ),
                            );
                          }
                        },
                  child: Text(l10n.placeUnblockAuthor),
                ),
              ),
            ),
          if (provider.loadingBlocks)
            const Center(child: CircularProgressIndicator())
          else if (provider.blocksFailure case final error?) ...[
            Text(FailureMessageMapper.localize(error, l10n)),
            TextButton(
              onPressed: provider.loadBlocks,
              child: Text(l10n.catalogRetry),
            ),
          ] else if (provider.blockedAuthors.isEmpty)
            Text(l10n.placeNoBlockedAuthors)
          else if (provider.hasMoreBlocks)
            TextButton(
              onPressed: () => provider.loadBlocks(more: true),
              child: Text(l10n.placeMoreReviewAuthors),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
