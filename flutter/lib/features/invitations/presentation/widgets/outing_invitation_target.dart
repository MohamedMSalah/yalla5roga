import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/pages/event_page.dart';

/// The outing is refreshed and authorized by notification navigation before entry.
class OutingInvitationTarget extends StatelessWidget {
  const OutingInvitationTarget({super.key, required this.outing});
  final Outing outing;
  @override
  Widget build(BuildContext context) {
    final current =
        context.select((OutingsProvider? p) => p?.findById(outing.id)) ??
        outing;
    return SingleChildScrollView(
      padding: Responsive.pagePadding(),
      child: OutingListTile(
        outing: current,
        invitation: true,
        onTap: () => Get.to(() => EventPage(event: current)),
      ),
    );
  }
}
