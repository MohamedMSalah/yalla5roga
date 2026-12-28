import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/outing_info_l10n.dart';
import 'package:yalla_5roga/features/outings/presentation/widgets/outing_info_style.dart';

/// Persistent full-width primary CTA anchored to the bottom of Outing Details.
class OutingChatBar extends StatelessWidget {
  const OutingChatBar({
    super.key,
    required this.outing,
    required this.onTap,
    this.disabled = false,
  });

  final Outing outing;
  final VoidCallback? onTap;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = OutingInfoStyle(context);
    final unread = context.select(
      (OutingChatProvider? chat) => chat?.unreadFor(outing.id) ?? 0,
    );
    final enabled = !disabled && onTap != null && outing.canOpenChat;
    final bg = enabled ? style.primaryButtonFill : style.surfaceMuted;
    final fg = enabled ? Colors.white : style.muted;
    final secondaryFg = enabled
        ? Colors.white.withValues(alpha: 0.85)
        : style.muted;

    final secondaryText = !outing.canOpenChat
        ? l10n.chatNeedsSuggestion
        : outing.isChatClosed
        ? l10n.outingChatClosedHint
        : unread > 0
        ? l10n.outingUnreadMessages(unread)
        : l10n.outingChatSubtitle;

    final badgeText = unread > 99 ? '${l10n.n(99)}+' : l10n.n(unread);
    final corners = BorderRadius.circular(OutingInfoStyle.buttonRadius);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.surface,
        border: Border(top: BorderSide(color: style.border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: Responsive.contentMaxWidth),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                OutingInfoStyle.pageHorizontalPadding,
                10,
                OutingInfoStyle.pageHorizontalPadding,
                12,
              ),
              child: Semantics(
                button: true,
                enabled: enabled,
                label: unread > 0
                    ? '${l10n.outingChat}, ${l10n.outingUnreadMessages(unread)}'
                    : l10n.outingChat,
                child: Material(
                  color: enabled ? Colors.transparent : bg,
                  borderRadius: corners,
                  clipBehavior: Clip.antiAlias,
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: enabled ? AppPalette.actionGradient : null,
                      color: enabled ? null : bg,
                      borderRadius: corners,
                      boxShadow: enabled
                          ? AppShadows.glow(AppColors.vividMagenta, alpha: 0.30)
                          : null,
                    ),
                    child: InkWell(
                      onTap: disabled ? null : onTap,
                      borderRadius: corners,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: OutingInfoStyle.chatBarHeight,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.chat_bubble_rounded,
                                size: OutingInfoStyle.chatIconSize,
                                color: fg,
                              ),
                              const SizedBox(
                                width: OutingInfoStyle.itemSpacing,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      l10n.outingChat,
                                      style: style.type(
                                        16,
                                        weight: FontWeight.w700,
                                        color: fg,
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      secondaryText,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: style.type(
                                        12,
                                        color: secondaryFg,
                                        height: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (unread > 0) ...[
                                const SizedBox(
                                  width: OutingInfoStyle.compactSpacing,
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: enabled
                                        ? AppColors.warmGold
                                        : style.accent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    child: Text(
                                      badgeText,
                                      style: style.type(
                                        12,
                                        weight: FontWeight.w800,
                                        color: enabled
                                            ? AppColors.indigoInk
                                            : Colors.white,
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 6),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: enabled ? Colors.white : style.surface,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(
                                    Icons.chevron_right_rounded,
                                    size: 24,
                                    color: enabled
                                        ? AppColors.brand700
                                        : style.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
