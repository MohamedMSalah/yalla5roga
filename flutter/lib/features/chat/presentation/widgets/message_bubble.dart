import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/app_bottom_sheet.dart';
import 'package:yalla_5roga/core/widgets/user_avatar.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_player.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_mentions.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_mention_text.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_voice_bubble.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/swipe_to_reply_wrapper.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.name,
    required this.mine,
    required this.members,
    this.currentUserId,
    this.grouped = false,
    this.onEdit,
    this.onDelete,
    this.onRetry,
    this.onReply,
    this.onTapReplyTarget,
    this.onTapStatus,
    this.highlighted = false,
    this.voicePlayer,
    this.voiceUploadProgress,
  });

  final ChatMessage message;
  final String name;
  final bool mine, grouped;
  final bool highlighted;
  final String? currentUserId;
  final List<GroupMember> members;
  final VoidCallback? onEdit, onDelete, onRetry, onReply, onTapStatus;
  final ValueChanged<String>? onTapReplyTarget;
  final ChatVoicePlayer? voicePlayer;
  final MediaUploadProgress? voiceUploadProgress;

  static String failureLabel(
    L10n l10n,
    ChatMessageFailureReason? reason,
  ) => switch (reason) {
    ChatMessageFailureReason.recordingFailed => l10n.voiceErrorRecordingFailed,
    ChatMessageFailureReason.audioFileInvalid => l10n.voiceErrorAudioInvalid,
    ChatMessageFailureReason.uploadFailed => l10n.voiceErrorUploadFailed,
    ChatMessageFailureReason.uploadTimeout => l10n.voiceErrorUploadTimeout,
    ChatMessageFailureReason.authFailed => l10n.voiceErrorAuthFailed,
    ChatMessageFailureReason.storageUnavailable =>
      l10n.voiceErrorStorageUnavailable,
    ChatMessageFailureReason.persistenceFailed =>
      l10n.voiceErrorPersistenceFailed,
    ChatMessageFailureReason.socketAckTimeout => l10n.voiceErrorSocketTimeout,
    ChatMessageFailureReason.networkFailed => l10n.voiceErrorNetworkFailed,
    ChatMessageFailureReason.chatClosed => l10n.voiceErrorChatClosed,
    ChatMessageFailureReason.forbidden => l10n.voiceErrorForbidden,
    ChatMessageFailureReason.deliveryFailed ||
    ChatMessageFailureReason.unknown ||
    null => l10n.chatMessageFailed,
  };

  Future<void> _actions(BuildContext context) async {
    final editable =
        !message.isVoice && onEdit != null && message.canEditAt(DateTime.now());
    final result = await AppBottomSheet.show<String>(
      context: context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l10n.messageOptions, style: context.texts.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          if (!message.isDeleted && onReply != null)
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: Text(context.l10n.reply),
              onTap: () => Navigator.pop(sheet, 'reply'),
            ),
          if (mine && !message.isDeleted && !message.isVoice && onEdit != null)
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(context.l10n.editMessage),
              subtitle: Text(
                editable
                    ? context.l10n.messageEditWindow
                    : context.l10n.messageEditExpired,
              ),
              enabled: editable,
              onTap: editable ? () => Navigator.pop(sheet, 'edit') : null,
            ),
          if (mine && !message.isDeleted && onDelete != null)
            ListTile(
              leading: Icon(Icons.delete_outline, color: context.colors.error),
              title: Text(
                context.l10n.deleteMessage,
                style: TextStyle(color: context.colors.error),
              ),
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (result == 'reply') onReply?.call();
    if (result == 'edit') onEdit?.call();
    if (result == 'delete') onDelete?.call();
  }

  Widget _buildQuotedPreview(
    BuildContext context,
    ChatReplyReference replyTo,
    Color foreground,
  ) {
    final l10n = context.l10n;
    final palette = context.palette;
    final matched = members.where((m) => m.id == replyTo.senderId).firstOrNull;
    final senderLabel =
        currentUserId != null && replyTo.senderId == currentUserId
        ? l10n.you
        : matched != null
        ? MemberDisplayName.resolve(matched)
        : (replyTo.sender.trim().isNotEmpty
              ? replyTo.sender.trim()
              : l10n.chatUnknownSender);

    final previewBg = mine
        ? Colors.black.withValues(alpha: 0.18)
        : palette.brandSoft;
    final barColor = mine ? Colors.white : palette.brand;
    final titleColor = mine ? Colors.white : palette.brandStrong;
    final bodyColor = mine
        ? Colors.white.withValues(alpha: 0.88)
        : palette.textSecondary;

    Widget content;
    if (replyTo.isDeleted) {
      content = Text(
        l10n.replyOriginalDeleted,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.texts.bodySmall?.copyWith(
          color: bodyColor,
          fontStyle: FontStyle.italic,
        ),
      );
    } else if (replyTo.isVoice) {
      final duration = l10n.formatAudioDuration(
        Duration(milliseconds: replyTo.audioDurationMs ?? 0),
      );
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.mic_rounded, size: 14, color: bodyColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '${l10n.replyPreviewVoice} · $duration',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.bodySmall?.copyWith(color: bodyColor),
            ),
          ),
        ],
      );
    } else if (replyTo.messageType == ChatMessageType.image) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_outlined, size: 14, color: bodyColor),
          const SizedBox(width: 4),
          Text(
            l10n.replyPreviewPhoto,
            style: context.texts.bodySmall?.copyWith(color: bodyColor),
          ),
        ],
      );
    } else if (replyTo.messageType == ChatMessageType.video) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_outlined, size: 14, color: bodyColor),
          const SizedBox(width: 4),
          Text(
            l10n.replyPreviewVideo,
            style: context.texts.bodySmall?.copyWith(color: bodyColor),
          ),
        ],
      );
    } else {
      final decoded = decodeChatMessageMentions(replyTo.text, members).text;
      content = Text(
        decoded,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.texts.bodySmall?.copyWith(color: bodyColor),
      );
    }

    final tappable = !replyTo.isDeleted && onTapReplyTarget != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('reply_quote_${message.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: tappable ? () => onTapReplyTarget!(replyTo.id) : null,
          child: Container(
            constraints: const BoxConstraints(minWidth: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: previewBg,
              borderRadius: BorderRadius.circular(10),
              border: Border(left: BorderSide(color: barColor, width: 3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  senderLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                content,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator(BuildContext context, L10n l10n) {
    final status = message.deliveryStatus;
    final indicator = switch (status) {
      MessageDeliveryStatus.pending => SizedBox(
        key: ValueKey('status_pending_${message.id}'),
        width: 12,
        height: 12,
        child: CircularProgressIndicator(
          strokeWidth: 1.6,
          color: Colors.white.withValues(alpha: 0.85),
        ),
      ),
      MessageDeliveryStatus.failed => Icon(
        Icons.error_outline,
        key: ValueKey('status_failed_${message.id}'),
        size: 14,
        color: AppColors.warmGold,
        semanticLabel: failureLabel(l10n, message.failureReason),
      ),
      MessageDeliveryStatus.sent => Icon(
        Icons.check,
        key: ValueKey('status_sent_${message.id}'),
        size: 14,
        color: Colors.white.withValues(alpha: 0.80),
        semanticLabel: l10n.messageStatusSent,
      ),
      MessageDeliveryStatus.delivered => Icon(
        Icons.check,
        key: ValueKey('status_delivered_${message.id}'),
        size: 14,
        color: AppColors.emeraldMint,
        semanticLabel: l10n.messageStatusDelivered,
      ),
      MessageDeliveryStatus.read => Icon(
        Icons.done_all,
        key: ValueKey('status_read_${message.id}'),
        size: 15,
        color: AppColors.skyTeal,
        semanticLabel: l10n.messageStatusRead,
      ),
    };

    final canInspect =
        !message.isDeleted &&
        !message.id.startsWith('local_') &&
        status != MessageDeliveryStatus.pending &&
        status != MessageDeliveryStatus.failed &&
        onTapStatus != null;

    if (!canInspect) return indicator;
    return InkWell(
      key: ValueKey('status_button_${message.id}'),
      borderRadius: BorderRadius.circular(8),
      onTap: onTapStatus,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        child: indicator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final foreground = mine ? Colors.white : palette.textPrimary;
    final statusText = switch (message.deliveryStatus) {
      MessageDeliveryStatus.pending => l10n.chatMessagePending,
      MessageDeliveryStatus.failed => failureLabel(l10n, message.failureReason),
      _ => null,
    };
    final deleted = message.isDeleted;
    final canOpenMenu =
        !deleted && (onReply != null || (mine && onDelete != null));
    final radius = BorderRadiusDirectional.only(
      topStart: const Radius.circular(20),
      topEnd: const Radius.circular(20),
      bottomStart: Radius.circular(mine ? 20 : 6),
      bottomEnd: Radius.circular(mine ? 6 : 20),
    );

    final card = Semantics(
      hint: canOpenMenu ? l10n.messageOptions : null,
      customSemanticsActions: canOpenMenu
          ? {
              CustomSemanticsAction(label: l10n.messageOptions): () =>
                  _actions(context),
            }
          : null,
      child: GestureDetector(
        onLongPress: canOpenMenu ? () => _actions(context) : null,
        child: Container(
          constraints: const BoxConstraints(
            minWidth: AppSizes.touchTarget,
            minHeight: AppSizes.touchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.compact,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            border: highlighted
                ? Border.all(color: AppColors.warmGold, width: 2)
                : mine
                ? Border.all(color: Colors.white.withValues(alpha: 0.16))
                : Border.all(color: palette.border),
            gradient: mine ? AppPalette.chatOutgoingGradient : null,
            color: mine ? null : palette.surface,
            borderRadius: radius,
            boxShadow: mine
                ? AppShadows.glow(AppColors.vividMagenta, alpha: 0.18)
                : null,
          ),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (!deleted && message.replyTo != null)
                _buildQuotedPreview(context, message.replyTo!, foreground),
              if (deleted)
                Text(
                  l10n.messageDeleted,
                  style: context.texts.bodyMedium?.copyWith(
                    color: foreground.withValues(alpha: 0.85),
                    fontStyle: FontStyle.italic,
                  ),
                )
              else if (message.isVoice)
                OutingChatVoiceBubble(
                  message: message,
                  mine: mine,
                  foreground: foreground,
                  player: voicePlayer,
                  uploadProgress: voiceUploadProgress,
                )
              else
                OutingChatMentionText(
                  text: message.text,
                  members: members,
                  style: (context.texts.bodyMedium ?? const TextStyle())
                      .copyWith(color: foreground, height: 1.38),
                  mentionStyle: (context.texts.bodyMedium ?? const TextStyle())
                      .copyWith(
                        color: mine ? Colors.white : palette.brandStrong,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              const SizedBox(height: AppSpacing.xs),
              Align(
                widthFactor: 1,
                heightFactor: 1,
                alignment: mine
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      message.sentAt == null
                          ? l10n.formatClock(message.time)
                          : l10n.formatTime(message.sentAt!.toLocal()),
                      style: context.texts.labelSmall?.copyWith(
                        color: mine
                            ? Colors.white.withValues(alpha: 0.85)
                            : palette.textSecondary,
                      ),
                    ),
                    if (mine) _buildStatusIndicator(context, l10n),
                    if (statusText != null)
                      Text(
                        statusText,
                        style: context.texts.labelSmall?.copyWith(
                          color: mine
                              ? Colors.white.withValues(alpha: 0.92)
                              : palette.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: foreground,
                    minimumSize: const Size(48, 40),
                  ),
                  child: Text(l10n.retry),
                ),
            ],
          ),
        ),
      ),
    );

    final row = Padding(
      padding: EdgeInsets.only(top: grouped ? AppSpacing.xs : AppSpacing.md),
      child: Align(
        alignment: mine
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: .9,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            textDirection: mine
                ? (context.isRtl ? TextDirection.ltr : TextDirection.rtl)
                : Directionality.of(context),
            children: [
              if (!grouped)
                UserAvatar(url: message.avatar ?? '', size: 36, enabled: false)
              else
                const SizedBox(width: 36),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Column(
                  crossAxisAlignment: mine
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    if (!grouped)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Text(
                          name,
                          style: context.texts.labelMedium?.copyWith(
                            color: mine
                                ? palette.brandStrong
                                : AppColors.vividMagenta,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    card,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return SwipeToReplyWrapper(
      mine: mine,
      enabled: !deleted && onReply != null,
      onReply: () => onReply?.call(),
      child: row,
    );
  }
}
