import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_icon_button.dart';

class AppPageBar extends StatelessWidget implements PreferredSizeWidget {
  const AppPageBar({
    super.key,
    this.title,
    this.subtitle,
    this.status,
    this.showBack = true,
    this.backIcon = Icons.arrow_back,
    this.onBack,
    this.backForeground,
    this.backBackground,
    this.trailingIcon,
    this.onTrailingTap,
    this.trailing,
    this.trailingOnRight = false,
  });

  final String? title;
  final String? subtitle;
  final Widget? status;
  final bool showBack;
  final IconData backIcon;
  final Color? backForeground, backBackground;
  final VoidCallback? onBack;
  final IconData? trailingIcon;
  final VoidCallback? onTrailingTap;
  final Widget? trailing;
  final bool trailingOnRight;

  static const _barHeight = 64.0;

  @override
  Size get preferredSize => Size.fromHeight(
    subtitle == null && status == null
        ? _barHeight
        : status != null
        ? _barHeight + 28
        : _barHeight + 12,
  );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final slot = SizedBox(width: 48.w.clamp(48.0, double.infinity));
    final trailingWidget =
        trailing ??
        (trailingIcon == null || onTrailingTap == null
            ? null
            : AppIconButton(icon: trailingIcon!, onTap: onTrailingTap!));

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: Responsive.padding(horizontal: 20, top: 8, bottom: 8),
        child: Row(
          textDirection: trailingOnRight ? TextDirection.ltr : null,
          children: [
            if (showBack)
              AppIconButton(
                icon: backIcon,
                foreground: backForeground,
                background: backBackground,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onTap: onBack ?? Get.back,
              )
            else
              slot,
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (title != null)
                    Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: Responsive.fontMd,
                      ),
                    ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 10.sp,
                      ),
                    ),
                  if (status != null) ...[const SizedBox(height: 2), status!],
                ],
              ),
            ),
            trailingWidget ?? slot,
          ],
        ),
      ),
    );
  }
}
