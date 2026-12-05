import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';

import 'group_page_colors.dart';
import 'group_page_menu_action.dart';

class GroupPageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GroupPageAppBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.directAction,
  });

  final String title;
  final List<GroupPageMenuAction> actions;
  final GroupPageMenuAction? directAction;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final style = GroupPageColors(context);
    final buttonStyle = IconButton.styleFrom(
      backgroundColor: directAction != null
          ? context.palette.surface
          : style.iconSurface,
      foregroundColor: directAction != null
          ? context.palette.brandStrong
          : (style.dark ? const Color(0xFFE7D7FF) : style.accent),
      side: BorderSide(
        color: directAction != null ? context.palette.border : style.border,
      ),
      shape: directAction != null ? const CircleBorder() : null,
      minimumSize: const Size.square(44),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  child: IconButton(
                    style: buttonStyle,
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    onPressed: Get.back,
                    icon: const BackButtonIcon(),
                  ),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleLarge?.copyWith(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        color: style.text,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: directAction != null
                      ? IconButton(
                          style: buttonStyle,
                          tooltip: directAction!.label,
                          onPressed: directAction!.onTap,
                          icon: Icon(directAction!.icon, size: 22),
                        )
                      : actions.isEmpty
                      ? null
                      : PopupMenuButton<GroupPageMenuAction>(
                          tooltip: MaterialLocalizations.of(context)
                              .showMenuTooltip,
                          icon: const Icon(Icons.more_vert, size: 22),
                          style: buttonStyle,
                          onSelected: (action) => action.onTap(),
                          itemBuilder: (_) => [
                            for (final action in actions)
                              PopupMenuItem(
                                value: action,
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(action.icon),
                                  title: Text(action.label),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
