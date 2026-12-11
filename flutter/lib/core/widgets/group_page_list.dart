import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupPageList extends StatelessWidget {
  const GroupPageList({super.key, required this.children, this.physics});
  final List<Widget> children;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
        child: SingleChildScrollView(
          physics: physics,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}
