import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_colors.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/theme/app_palette.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_mentions.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_voice_recorder_bar.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

class MessageComposer extends StatelessWidget {
  const MessageComposer({
    super.key,
    required this.closed,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.chatClosedLabel,
    required this.chatClosedHint,
    required this.onSend,
    this.busy = false,
    this.onCancelEdit,
    this.replyingTo,
    this.replySenderName,
    this.onCancelReply,
    this.members = const [],
    this.onMention,
    this.mentionMenuOpen = false,
    this.isRecording = false,
    this.recordingDuration = Duration.zero,
    this.recordingLevels = const [],
    this.onStartRecording,
    this.onCancelRecording,
    this.onSendRecording,
  });

  final bool closed, busy, mentionMenuOpen, isRecording;
  final VoidCallback? onCancelEdit, onCancelReply, onMention;
  final ChatMessage? replyingTo;
  final String? replySenderName;
  final List<GroupMember> members;
  final VoidCallback? onStartRecording, onCancelRecording, onSendRecording;
  final Duration recordingDuration;
  final List<int> recordingLevels;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText, chatClosedLabel, chatClosedHint;
  final VoidCallback onSend;

  Widget _buildReplyPreview(BuildContext context, ChatMessage target) {
    final l10n = context.l10n;
    final palette = context.palette;
    final sender = replySenderName?.trim().isNotEmpty == true
        ? replySenderName!.trim()
        : (target.sender.trim().isNotEmpty
              ? target.sender.trim()
              : l10n.chatUnknownSender);

    Widget preview;
    if (target.isDeleted) {
      preview = Text(
        l10n.replyOriginalDeleted,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.texts.bodySmall?.copyWith(
          color: palette.textSecondary,
          fontStyle: FontStyle.italic,
        ),
      );
    } else if (target.isVoice) {
      final duration = l10n.formatAudioDuration(
        Duration(milliseconds: target.audioDurationMs ?? 0),
      );
      preview = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.mic_rounded, size: 15, color: palette.brandStrong),
          const SizedBox(width: 4),
          Text(
            '${l10n.replyPreviewVoice} · $duration',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.bodySmall?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      );
    } else if (target.isImage) {
      preview = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_outlined, size: 15, color: palette.brandStrong),
          const SizedBox(width: 4),
          Text(
            l10n.replyPreviewPhoto,
            style: context.texts.bodySmall?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      );
    } else if (target.isVideo) {
      preview = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_outlined, size: 15, color: palette.brandStrong),
          const SizedBox(width: 4),
          Text(
            l10n.replyPreviewVideo,
            style: context.texts.bodySmall?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      );
    } else {
      final decoded = decodeChatMessageMentions(target.text, members).text;
      preview = Text(
        decoded,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.texts.bodySmall?.copyWith(color: palette.textSecondary),
      );
    }

    return Container(
      key: const ValueKey('chat_reply_preview'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: palette.brandSoft,
        borderRadius: BorderRadius.circular(14),
        border: BorderDirectional(
          start: BorderSide(color: palette.brand, width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.replyingTo(sender),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall?.copyWith(
                    color: palette.brandStrong,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                preview,
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('chat_cancel_reply_button'),
            tooltip: l10n.cancelReply,
            visualDensity: VisualDensity.compact,
            onPressed: onCancelReply,
            icon: Icon(Icons.close_rounded, size: 18, color: palette.textMuted),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final outerDirection = Directionality.of(context);
    final activeReply = onCancelEdit == null ? replyingTo : null;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
        boxShadow: AppShadows.floating(palette.shadow),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: Responsive.padding(horizontal: 12, vertical: 10),
          child: closed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            chatClosedLabel,
                            style: context.texts.titleSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      chatClosedHint,
                      textAlign: TextAlign.center,
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (activeReply != null)
                      _buildReplyPreview(context, activeReply),
                    AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.standard),
                      child: isRecording && onSendRecording != null
                          ? OutingChatVoiceRecorderBar(
                              elapsed: recordingDuration,
                              levels: recordingLevels,
                              busy: busy,
                              onCancel: onCancelRecording ?? () {},
                              onSend: onSendRecording!,
                            )
                          : Column(
                              key: const ValueKey('text_composer_bar'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (onCancelEdit != null)
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                        color: palette.brandStrong,
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Text(
                                          context.l10n.editMessage,
                                          style: context.texts.labelLarge,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: context.l10n.cancel,
                                        onPressed: onCancelEdit,
                                        icon: const Icon(Icons.close),
                                      ),
                                    ],
                                  ),
                                ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: controller,
                                  builder: (context, value, _) {
                                    final showCounter =
                                        value.text.length > 1800;
                                    final canSendText =
                                        !busy && value.text.trim().isNotEmpty;
                                    return Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        if (onCancelEdit == null &&
                                            onStartRecording != null) ...[
                                          Padding(
                                            padding: EdgeInsets.only(
                                              bottom: showCounter ? 20 : 0,
                                            ),
                                            child: IconButton(
                                              key: const ValueKey(
                                                'chat_mic_button',
                                              ),
                                              tooltip: context
                                                  .l10n
                                                  .recordVoiceMessage,
                                              style: IconButton.styleFrom(
                                                minimumSize: const Size.square(
                                                  AppSizes.touchTarget,
                                                ),
                                                backgroundColor:
                                                    palette.surfaceMuted,
                                                foregroundColor:
                                                    palette.brandStrong,
                                                shape: const CircleBorder(),
                                                side: BorderSide(
                                                  color: palette.border,
                                                ),
                                              ),
                                              onPressed: busy
                                                  ? null
                                                  : onStartRecording,
                                              icon: const Icon(
                                                Icons.mic_none_rounded,
                                                size: 24,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Expanded(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              AnimatedBuilder(
                                                animation: focusNode,
                                                builder: (context, child) =>
                                                    Container(
                                                      decoration: BoxDecoration(
                                                        color:
                                                            palette.inputFill,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              24,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              focusNode.hasFocus
                                                              ? palette.brand
                                                              : palette.border,
                                                          width:
                                                              focusNode.hasFocus
                                                              ? 1.8
                                                              : 1,
                                                        ),
                                                      ),
                                                      child: child,
                                                    ),
                                                child: Row(
                                                  // Fixed physical LEFT position for @ in both Arabic and English.
                                                  textDirection:
                                                      TextDirection.ltr,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.end,
                                                  children: [
                                                    Semantics(
                                                      button: true,
                                                      toggled: mentionMenuOpen,
                                                      label: context
                                                          .l10n
                                                          .mentionSomeone,
                                                      child: IconButton(
                                                        key: const ValueKey(
                                                          'chat_mention_button',
                                                        ),
                                                        tooltip: context
                                                            .l10n
                                                            .mentionSomeone,
                                                        style: IconButton.styleFrom(
                                                          minimumSize: const Size(
                                                            AppSizes
                                                                .touchTarget,
                                                            AppSizes
                                                                .touchTarget,
                                                          ),
                                                          backgroundColor:
                                                              mentionMenuOpen
                                                              ? palette
                                                                    .brandSoft
                                                              : null,
                                                        ),
                                                        onPressed: onMention,
                                                        icon: Icon(
                                                          Icons
                                                              .alternate_email_rounded,
                                                          color: mentionMenuOpen
                                                              ? palette.brand
                                                              : palette
                                                                    .brandStrong,
                                                        ),
                                                      ),
                                                    ),
                                                    Expanded(
                                                      child: Directionality(
                                                        textDirection:
                                                            outerDirection,
                                                        child: TextField(
                                                          controller:
                                                              controller,
                                                          focusNode: focusNode,
                                                          minLines: 1,
                                                          maxLines: 5,
                                                          maxLength: 2000,
                                                          textInputAction:
                                                              TextInputAction
                                                                  .newline,
                                                          buildCounter: (
                                                            context, {
                                                            required currentLength,
                                                            required isFocused,
                                                            maxLength,
                                                          }) => null,
                                                          decoration: InputDecoration(
                                                            hintText: hintText,
                                                            isDense: true,
                                                            filled: false,
                                                            border: InputBorder
                                                                .none,
                                                            enabledBorder:
                                                                InputBorder
                                                                    .none,
                                                            focusedBorder:
                                                                InputBorder
                                                                    .none,
                                                            disabledBorder:
                                                                InputBorder
                                                                    .none,
                                                            errorBorder:
                                                                InputBorder
                                                                    .none,
                                                            focusedErrorBorder:
                                                                InputBorder
                                                                    .none,
                                                            contentPadding:
                                                                const EdgeInsets.fromLTRB(
                                                                  4,
                                                                  12,
                                                                  16,
                                                                  12,
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (showCounter)
                                                Padding(
                                                  padding:
                                                      const EdgeInsetsDirectional.only(
                                                        top: 4,
                                                        start: 12,
                                                      ),
                                                  child: Text(
                                                    context.l10n.digits(
                                                      '${value.text.length}/2000',
                                                    ),
                                                    style: context
                                                        .texts
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color:
                                                              palette.textMuted,
                                                        ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Padding(
                                          padding: EdgeInsets.only(
                                            bottom: showCounter ? 20 : 0,
                                          ),
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: canSendText
                                                  ? AppPalette.actionGradient
                                                  : null,
                                              color: canSendText
                                                  ? null
                                                  : palette.brandSoft,
                                              boxShadow: canSendText
                                                  ? AppShadows.glow(
                                                      AppColors.vividMagenta,
                                                      alpha: 0.28,
                                                    )
                                                  : null,
                                            ),
                                            child: IconButton(
                                              key: const ValueKey(
                                                'chat_send_button',
                                              ),
                                              tooltip: onCancelEdit == null
                                                  ? context.l10n.sendMessage
                                                  : context.l10n.saveChanges,
                                              style: IconButton.styleFrom(
                                                backgroundColor:
                                                    Colors.transparent,
                                                foregroundColor: canSendText
                                                    ? Colors.white
                                                    : palette.textSecondary,
                                                disabledForegroundColor:
                                                    palette.textSecondary,
                                                minimumSize: const Size(
                                                  AppSizes.touchTarget,
                                                  AppSizes.touchTarget,
                                                ),
                                                shape: const CircleBorder(),
                                              ),
                                              onPressed: canSendText
                                                  ? onSend
                                                  : null,
                                              icon: busy
                                                  ? SizedBox(
                                                      width: 20,
                                                      height: 20,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: palette
                                                                .textSecondary,
                                                          ),
                                                    )
                                                  : Icon(
                                                      onCancelEdit == null
                                                          ? Icons.send_rounded
                                                          : Icons.check_rounded,
                                                      textDirection:
                                                          outerDirection,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

typedef OutingChatComposer = MessageComposer;
