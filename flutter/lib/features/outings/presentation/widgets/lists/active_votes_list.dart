import 'package:flutter/material.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/cards/outing_list_tile.dart';

class ActiveVotesList extends StatelessWidget {
  const ActiveVotesList({super.key, required this.items, required this.onOpen});

  final List<Outing> items;
  final ValueChanged<Outing> onOpen;

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final outing = items[index];
        return Padding(
          key: ValueKey(outing.id),
          padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
          child: OutingListTile(outing: outing, onTap: () => onOpen(outing)),
        );
      },
    );
  }
}
