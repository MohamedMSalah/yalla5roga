import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

/// WhatsApp/Telegram-style horizontal swipe-to-reply wrapper.
///
/// Mandatory physical screen swipe directions (never reversed in RTL):
/// - Own messages (`mine == true`): swipe LEFT (`dx < 0`) to reply.
/// - Other participants' messages (`mine == false`): swipe RIGHT (`dx > 0`) to reply.
class SwipeToReplyWrapper extends StatefulWidget {
  const SwipeToReplyWrapper({
    super.key,
    required this.mine,
    required this.enabled,
    required this.onReply,
    required this.child,
    this.swipeThreshold = 56.0,
    this.maxDragExtent = 72.0,
  });

  final bool mine;
  final bool enabled;
  final VoidCallback onReply;
  final Widget child;
  final double swipeThreshold;
  final double maxDragExtent;

  @override
  State<SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _resetController;
  Animation<double>? _resetAnimation;
  double _dragOffset = 0;
  bool _crossedThreshold = false;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _resetController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addListener(() {
          if (_resetAnimation != null && mounted) {
            setState(() => _dragOffset = _resetAnimation!.value);
          }
        });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    _resetController.stop();
    _resetAnimation = null;
    _crossedThreshold = false;
    _triggered = false;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled) return;
    final dx = details.delta.dx;
    final next = _dragOffset + dx;
    // Enforce exact physical screen direction:
    // mine -> LEFT only ([-maxDragExtent, 0])
    // others -> RIGHT only ([0, maxDragExtent])
    final clamped = widget.mine
        ? next.clamp(-widget.maxDragExtent, 0.0)
        : next.clamp(0.0, widget.maxDragExtent);
    final distance = clamped.abs();
    final nowCrossed = distance >= widget.swipeThreshold;
    if (nowCrossed && !_crossedThreshold) {
      _crossedThreshold = true;
      HapticFeedback.lightImpact();
    } else if (!nowCrossed && _crossedThreshold) {
      _crossedThreshold = false;
    }
    if (clamped != _dragOffset) {
      setState(() => _dragOffset = clamped);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!widget.enabled) return;
    if (_crossedThreshold && !_triggered) {
      _triggered = true;
      widget.onReply();
    }
    _animateBack();
  }

  void _onHorizontalDragCancel() {
    _crossedThreshold = false;
    _animateBack();
  }

  void _animateBack() {
    if (_dragOffset == 0) return;
    _resetAnimation = Tween<double>(begin: _dragOffset, end: 0).animate(
      CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic),
    );
    _resetController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final progress = (_dragOffset.abs() / widget.swipeThreshold).clamp(
      0.0,
      1.0,
    );
    final palette = context.palette;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      child: Stack(
        alignment: widget.mine ? Alignment.centerRight : Alignment.centerLeft,
        clipBehavior: Clip.none,
        children: [
          if (_dragOffset != 0)
            Positioned(
              left: widget.mine ? null : 6,
              right: widget.mine ? 6 : null,
              child: Opacity(
                opacity: progress,
                child: Transform.scale(
                  scale: 0.5 + (0.5 * progress),
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: progress >= 1.0
                          ? AppColors.electricViolet
                          : palette.brandSoft,
                      border: Border.all(
                        color: progress >= 1.0
                            ? AppColors.electricViolet
                            : palette.brandSoftBorder,
                      ),
                    ),
                    child: Icon(
                      Icons.reply_rounded,
                      size: 18,
                      color: progress >= 1.0
                          ? Colors.white
                          : palette.brandStrong,
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
