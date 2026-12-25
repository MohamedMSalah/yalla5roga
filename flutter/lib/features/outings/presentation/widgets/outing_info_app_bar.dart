import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/loading_indicator.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

class OutingInfoAppBar extends StatelessWidget implements PreferredSizeWidget {
  const OutingInfoAppBar({
    super.key,
    required this.title,
    required this.toolbarHeight,
    required this.participant,
    required this.owner,
    required this.bookmarked,
    required this.bookmarkBounce,
    required this.bookmarkKey,
    required this.saving,
    required this.onBookmark,
    required this.actionsDisabled,
    required this.canEdit,
    required this.onAction,
  });

  final String title;
  final double toolbarHeight;
  final bool participant;
  final bool owner;
  final bool bookmarked;
  final Animation<double> bookmarkBounce;
  final GlobalKey bookmarkKey;
  final bool saving;
  final VoidCallback onBookmark;
  final bool actionsDisabled;
  final bool canEdit;
  final ValueChanged<OutingInfoAction> onAction;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);
    final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;
    return AppBar(
      toolbarHeight: toolbarHeight,
      automaticallyImplyLeading: false,
      backgroundColor: style.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      title: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: Padding(
            // Align the 42dp visual boxes inside 48dp touch targets with the
            // 16dp horizontal page gutter (16 - (48 - 42) / 2 = 13).
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 13),
            child: Row(
              children: [
                Tooltip(
                  message: backTooltip,
                  child: Semantics(
                    label: backTooltip,
                    button: true,
                    child: InkWell(
                      onTap: () => Navigator.maybePop(context),
                      borderRadius: BorderRadius.circular(
                        OutingInfoStyle.buttonRadius,
                      ),
                      child: _AppBarActionBox(
                        background: style.control,
                        borderColor: style.border,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: OutingInfoStyle.appBarIconSize,
                          color: style.text,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.type(
                      18,
                      weight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
                if (participant) ...[
                  const SizedBox(width: 4),
                  ScaleTransition(
                    scale: TweenSequence<double>([
                      TweenSequenceItem(
                        tween: Tween(begin: 1.0, end: 1.18),
                        weight: 45,
                      ),
                      TweenSequenceItem(
                        tween: Tween(begin: 1.18, end: 1.0),
                        weight: 55,
                      ),
                    ]).animate(bookmarkBounce),
                    child: KeyedSubtree(
                      key: bookmarkKey,
                      child: _BookmarkAction(
                        bookmarked: bookmarked,
                        saving: saving,
                        tooltip: bookmarked
                            ? l10n.unsaveOutingAction
                            : l10n.saveOutingAction,
                        onTap: onBookmark,
                      ),
                    ),
                  ),
                ],
                if (owner) ...[
                  const SizedBox(width: 2),
                  PopupMenuButton<OutingInfoAction>(
                    tooltip: l10n.outingActionsLabel,
                    enabled: !actionsDisabled,
                    padding: EdgeInsets.zero,
                    splashRadius: OutingInfoStyle.appBarActionVisualSize / 2,
                    onSelected: onAction,
                    itemBuilder: (_) => [
                      if (canEdit) ...[
                        PopupMenuItem(
                          value: OutingInfoAction.edit,
                          child: Text(l10n.editOuting),
                        ),
                        PopupMenuItem(
                          value: OutingInfoAction.cancel,
                          child: Text(l10n.cancelOuting),
                        ),
                      ],
                      PopupMenuItem(
                        value: OutingInfoAction.delete,
                        child: Text(l10n.deleteOuting),
                      ),
                    ],
                    child: Semantics(
                      label: l10n.outingActionsLabel,
                      button: true,
                      enabled: !actionsDisabled,
                      child: _AppBarActionBox(
                        background: style.control,
                        borderColor: style.border,
                        child: Icon(
                          Icons.more_horiz_rounded,
                          size: OutingInfoStyle.appBarIconSize,
                          color: actionsDisabled ? style.muted : style.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BookmarkAction extends StatelessWidget {
  const _BookmarkAction({
    required this.bookmarked,
    required this.saving,
    required this.tooltip,
    required this.onTap,
  });

  final bool bookmarked;
  final bool saving;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = OutingInfoStyle(context);
    final iconColor = bookmarked ? style.icon : style.text;
    final reduce = AppMotion.reduce(context);
    final glyph = AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      switchInCurve: AppMotion.enter,
      switchOutCurve: AppMotion.exit,
      transitionBuilder: (child, animation) => reduce
          ? child
          : FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
                child: child,
              ),
            ),
      child: saving
          ? LoadingIndicator(
              key: const ValueKey('loading'),
              size: 18,
              strokeWidth: 2,
              color: iconColor,
            )
          : Icon(
              bookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              key: ValueKey(bookmarked),
              size: OutingInfoStyle.appBarIconSize,
              color: iconColor,
            ),
    );

    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        button: true,
        selected: bookmarked,
        child: InkWell(
          onTap: saving ? null : onTap,
          borderRadius: BorderRadius.circular(OutingInfoStyle.buttonRadius),
          child: _AppBarActionBox(
            background: bookmarked ? style.palette.brandSoft : style.control,
            borderColor: bookmarked
                ? style.palette.brandSoftBorder
                : style.border,
            child: glyph,
          ),
        ),
      ),
    );
  }
}

/// Uniform 48×48 touch target wrapping a centered 42×42 visual button box.
class _AppBarActionBox extends StatelessWidget {
  const _AppBarActionBox({
    required this.background,
    required this.borderColor,
    required this.child,
  });

  final Color background;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: OutingInfoStyle.touchTarget,
      child: Center(
        child: Container(
          width: OutingInfoStyle.appBarActionVisualSize,
          height: OutingInfoStyle.appBarActionVisualSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(OutingInfoStyle.buttonRadius),
            border: Border.all(color: borderColor),
          ),
          child: child,
        ),
      ),
    );
  }
}

enum OutingInfoAction { edit, cancel, delete }
