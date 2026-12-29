import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_network_image.dart';

/// Overlapping circular avatar cluster for group cards, hero cards, outing cards,
/// outing overview rows, and group chat lists.
class AppAvatarStack extends StatelessWidget {
  const AppAvatarStack({
    super.key,
    required this.urls,
    this.size = 24,
    this.maxVisible = 4,
    this.borderColor,
    this.borderWidth = 1.6,
  });

  final List<String> urls;
  final double size;
  final int maxVisible;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final visible = urls.take(maxVisible).toList(growable: false);
    final step = size * 0.68;
    final width = size + (visible.length - 1) * step;
    final ring = borderColor ?? (p.isDark ? p.surface : Colors.white);

    return SizedBox(
      width: width,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            PositionedDirectional(
              start: i * step,
              top: 0,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ring, width: borderWidth),
                  color: p.surfaceSoft,
                ),
                child: ClipOval(
                  child: visible[i].trim().isEmpty
                      ? Icon(
                          Icons.person_rounded,
                          size: size * 0.58,
                          color: p.brandStrong,
                        )
                      : AppNetworkImage(
                          url: visible[i].trim(),
                          width: size,
                          height: size,
                          fade: false,
                          placeholder: Icon(
                            Icons.person_rounded,
                            size: size * 0.58,
                            color: p.brandStrong,
                          ),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
