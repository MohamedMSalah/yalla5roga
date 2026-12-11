import 'package:flutter/material.dart';

import 'smart_meetup_map_page.dart';

class GroupSmartMeetupPage extends StatelessWidget {
  const GroupSmartMeetupPage({
    super.key,
    required this.groupId,
    this.selectionLimit,
  });

  final String groupId;
  final int? selectionLimit;

  @override
  Widget build(BuildContext context) => SmartMeetupMapPage(
    groupId: groupId,
    options: null,
    selectionLimit: selectionLimit,
  );
}
