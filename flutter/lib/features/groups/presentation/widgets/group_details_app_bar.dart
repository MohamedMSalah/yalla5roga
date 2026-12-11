import 'package:yalla_5roga/core/widgets/group_page_app_bar.dart';

class GroupDetailsAppBar extends GroupPageAppBar {
  const GroupDetailsAppBar({
    super.key,
    required super.title,
    super.directAction,
    super.toolbarHeight,
  }) : super(circularControls: true);
}
