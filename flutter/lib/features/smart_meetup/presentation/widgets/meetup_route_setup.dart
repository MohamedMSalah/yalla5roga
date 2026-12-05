import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/features/starting_location/domain/entities/effective_starting_location.dart';
import 'package:yalla_5roga/features/starting_location/presentation/widgets/starting_location_editor.dart';

import '../providers/meetup_search_provider.dart';

class MeetupRouteSetup extends StatelessWidget {
  const MeetupRouteSetup({super.key});

  @override
  Widget build(BuildContext context) {
    final search = context.read<MeetupSearchProvider>();
    return StartingLocationEditor(
      scope: (context: StartingLocationContext.meetup, id: search.id),
      inputVersion: search.search?.inputVersion,
      actionOnly: true,
      onChanged: search.recheckInputs,
    );
  }
}
