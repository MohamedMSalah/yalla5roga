import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import '../../domain/entities/meetup_discovery.dart';
import '../providers/meetup_search_provider.dart';

class SmartMeetupContinueButton extends StatelessWidget {
  const SmartMeetupContinueButton({super.key});
  @override
  Widget build(BuildContext context) {
    final search = context.watch<MeetupSearchProvider>();
    if (!search.canContinue ||
        search.failure != null ||
        search.search?.status == MeetupSearchStatus.failed ||
        search.search?.status == MeetupSearchStatus.temporaryRoutingFailure) {
      return const SizedBox.shrink();
    }
    final status = search.search?.status;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: search.more,
        icon: const Icon(Icons.travel_explore_rounded),
        label: Text(
          status == null || status.ended || search.staleSearch
              ? context.l10n.meetupFindAction
              : context.l10n.meetupSearchMoreAction,
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          foregroundColor: context.palette.brandStrong,
          side: BorderSide(color: context.palette.brandSoftBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}
