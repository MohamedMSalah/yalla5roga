import 'package:flutter/material.dart';

import 'package:yalla_5roga/features/smart_meetup/presentation/providers/meetup_map_state.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_map_canvas.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_map_dock.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_map_header.dart';

class StandaloneMeetupResultsLayout extends StatelessWidget {
  const StandaloneMeetupResultsLayout({
    super.key,
    required this.groupId,
    required this.onFilters,
    required this.onList,
    required this.onMap,
    required this.listView,
    required this.sheet,
    required this.onSheetMinimum,
    required this.onUse,
    required this.onDetails,
    required this.onVoting,
    required this.selectionLimit,
  });

  final String? groupId;
  final VoidCallback onFilters;
  final VoidCallback onList;
  final VoidCallback onMap;
  final bool listView;
  final DraggableScrollableController sheet;
  final ValueChanged<double> onSheetMinimum;
  final void Function(String, Set<String>) onUse;
  final ValueChanged<MeetupPlaceSelection> onDetails;
  final VoidCallback onVoting;
  final int selectionLimit;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          SmartMeetupMapHeader(
            groupId: groupId,
            onFilters: onFilters,
            onList: onList,
            onMap: onMap,
            listView: listView,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final minimumSheetSize =
                    ((120 + MediaQuery.textScalerOf(context).scale(28)) /
                            constraints.maxHeight)
                        .clamp(.24, 1.0);
                onSheetMinimum(minimumSheetSize);
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Offstage(
                        offstage: listView,
                        child: const SmartMeetupMapCanvas(),
                      ),
                    ),
                    DraggableScrollableSheet(
                      controller: sheet,
                      initialChildSize: .44.clamp(minimumSheetSize, 1.0),
                      minChildSize: minimumSheetSize,
                      maxChildSize: 1,
                      builder: (context, scrollController) =>
                          SmartMeetupMapDock(
                            scrollController: scrollController,
                            onUse: onUse,
                            onDetails: onDetails,
                            onVoting: onVoting,
                            selectionLimit: selectionLimit,
                          ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
