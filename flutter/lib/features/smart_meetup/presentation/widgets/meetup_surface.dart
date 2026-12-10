import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class MeetupSurface extends StatelessWidget {
  const MeetupSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: context.palette.border),
      boxShadow: [
        BoxShadow(
          color: context.palette.shadow,
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}
