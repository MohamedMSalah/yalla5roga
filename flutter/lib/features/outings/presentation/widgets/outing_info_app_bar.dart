import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_icon_button.dart';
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
    return AppBar(
      toolbarHeight: toolbarHeight,
      automaticallyImplyLeading: false,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      title: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 12),
            child: Row(
              children: [
                AppIconButton(
                  icon: Icons.arrow_back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  background: style.control,
                  visualSize: 38,
                  borderColor: style.border,
                  foreground: style.icon,
                  onTap: () => Navigator.maybePop(context),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.type(20, weight: FontWeight.w700),
                  ),
                ),
                if (participant) ...[
                  const SizedBox(width: 6),
                  ScaleTransition(
                    scale: TweenSequence<double>([
                      TweenSequenceItem(
                        tween: Tween(begin: 1.0, end: 1.22),
                        weight: 45,
                      ),
                      TweenSequenceItem(
                        tween: Tween(begin: 1.22, end: 1.0),
                        weight: 55,
                      ),
                    ]).animate(bookmarkBounce),
                    child: KeyedSubtree(
                      key: bookmarkKey,
                      child: AppIconButton(
                        icon: bookmarked
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        tooltip: bookmarked
                            ? l10n.unsaveOutingAction
                            : l10n.saveOutingAction,
                        foreground: bookmarked ? style.accent : style.icon,
                        background: style.control,
                        visualSize: 38,
                        borderColor: style.border,
                        isLoading: saving,
                        onTap: onBookmark,
                      ),
                    ),
                  ),
                ],
                if (owner) ...[
                  const SizedBox(width: 5),
                  Material(
                    color: style.control,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: style.border),
                    ),
                    child: PopupMenuButton<OutingInfoAction>(
                      tooltip: l10n.outingActionsLabel,
                      enabled: !actionsDisabled,
                      icon: Icon(Icons.more_horiz, color: style.icon, size: 22),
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

enum OutingInfoAction { edit, cancel, delete }
