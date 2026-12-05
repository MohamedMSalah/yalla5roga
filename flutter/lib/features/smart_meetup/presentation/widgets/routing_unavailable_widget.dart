import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class RoutingUnavailableWidget extends StatelessWidget {
  const RoutingUnavailableWidget({super.key});

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.route_outlined),
      title: Text(context.l10n.meetupRoutingUnavailable),
      subtitle: Text(context.l10n.meetupRoutingHint),
    ),
  );
}
