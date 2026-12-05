import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Tests the painted bounds of an already laid-out child of a scrollable.
bool intersectsViewport(BuildContext? context) {
  if (context == null || !context.mounted) return false;
  final child = context.findRenderObject();
  if (child is! RenderBox || !child.attached || !child.hasSize) return false;
  final Object? viewport = RenderAbstractViewport.maybeOf(child);
  if (viewport is! RenderBox || !viewport.attached || !viewport.hasSize) {
    return false;
  }
  final bounds = MatrixUtils.transformRect(
    child.getTransformTo(viewport),
    Offset.zero & child.size,
  );
  final visible = bounds.intersect(Offset.zero & viewport.size);
  return visible.width > 0 && visible.height >= child.size.height.clamp(1, 24);
}
