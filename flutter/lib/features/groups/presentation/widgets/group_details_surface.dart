import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

class GroupDetailsSurface extends StatelessWidget {
  const GroupDetailsSurface({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.surface,
    elevation: 2,
    shadowColor: context.palette.shadow,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.palette.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    ),
  );
}
