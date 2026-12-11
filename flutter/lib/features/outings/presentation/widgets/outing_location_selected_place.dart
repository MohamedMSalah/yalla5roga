import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/map_controls.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/place_reviews/presentation/widgets/ratings_summary_widget.dart';

class OutingLocationSelectedPlace extends StatelessWidget {
  const OutingLocationSelectedPlace({
    super.key,
    required this.place,
    required this.index,
    required this.count,
    required this.onFocus,
    required this.onRemove,
    required this.onMove,
  });

  final Place place;
  final int index;
  final int count;
  final VoidCallback onFocus;
  final VoidCallback onRemove;
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MapSelectedLocationCard(
      title: '${l10n.n(index + 1)}. ${place.name}',
      subtitle: place.area,
      metadata: RatingsSummaryWidget(
        placeId: place.id,
        statistics: place.ratingStatistics,
        compact: true,
      ),
      imageUrl: place.imageUrl,
      onTap: onFocus,
      selected: true,
      trailing: PopupMenuButton<int>(
        tooltip: l10n.mapEditPlace(place.name),
        onSelected: (value) => value == 0 ? onRemove() : onMove(value),
        itemBuilder: (_) => [
          if (index > 0) PopupMenuItem(value: -1, child: Text(l10n.mapMoveUp)),
          if (index + 1 < count)
            PopupMenuItem(value: 1, child: Text(l10n.mapMoveDown)),
          PopupMenuItem(value: 0, child: Text(l10n.mapRemovePlace)),
        ],
      ),
    );
  }
}
