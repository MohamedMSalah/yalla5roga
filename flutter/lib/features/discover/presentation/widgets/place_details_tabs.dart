import 'package:flutter/material.dart';

class PlaceTabsHeader extends SliverPersistentHeaderDelegate {
  PlaceTabsHeader({
    required this.tabs,
    required this.color,
    required this.height,
  });
  final TabBar tabs;
  final Color color;
  final double height;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(color: color, child: tabs);
  @override
  bool shouldRebuild(covariant PlaceTabsHeader oldDelegate) =>
      oldDelegate.tabs != tabs ||
      oldDelegate.color != color ||
      oldDelegate.height != height;
}

class KeepAlivePlaceTab extends StatefulWidget {
  const KeepAlivePlaceTab({super.key, required this.child});
  final Widget child;

  @override
  State<KeepAlivePlaceTab> createState() => _KeepAlivePlaceTabState();
}

class _KeepAlivePlaceTabState extends State<KeepAlivePlaceTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
