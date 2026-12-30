import 'package:flutter/material.dart';

import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/widgets/app_empty_state.dart';
import 'package:yalla_5roga/core/widgets/app_error_state.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_player.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_message_list.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_skeleton.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

class OutingChatTimeline extends StatelessWidget {
  const OutingChatTimeline({
    super.key,
    required this.outingId,
    required this.chat,
    required this.messages,
    required this.members,
    required this.closed,
    required this.currentUserId,
    required this.currentUserName,
    required this.highlightedMessageId,
    required this.onVisibleMessage,
    this.onVisibleMessages,
    required this.onEdit,
    this.onReply,
    this.onTapReplyTarget,
    this.onTapStatus,
    this.voicePlayer,
  });

  final String outingId;
  final OutingChatProvider chat;
  final List<ChatMessage> messages;
  final List<GroupMember> members;
  final bool closed;
  final String? currentUserId;
  final String? currentUserName;
  final String? highlightedMessageId;
  final bool Function(ChatMessage) onVisibleMessage;
  final void Function(List<ChatMessage>)? onVisibleMessages;
  final ValueChanged<ChatMessage> onEdit;
  final ValueChanged<ChatMessage>? onReply, onTapStatus;
  final ValueChanged<String>? onTapReplyTarget;
  final ChatVoicePlayer? voicePlayer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Expanded(
      child: chat.isInitialLoadingFor(outingId)
          ? const OutingChatSkeleton()
          : messages.isEmpty && chat.errorMessage != null
          ? AppErrorState(
              message: chat.errorMessage!,
              onRetry: () => chat.load(outingId, forceRefresh: true),
            )
          : messages.isEmpty
          ? AppEmptyState(
              icon: Icons.chat_bubble_outline,
              message: l10n.noChatMessages,
              subtitle: closed ? l10n.chatClosedHint : l10n.noChatMessagesHint,
            )
          : OutingChatMessageList(
              key: ValueKey((outingId, currentUserId)),
              highlightedMessageId: highlightedMessageId,
              onVisibleMessage: onVisibleMessage,
              onVisibleMessages: onVisibleMessages,
              messages: messages,
              members: members,
              onReply: closed ? null : onReply,
              onTapReplyTarget: onTapReplyTarget,
              onTapStatus: onTapStatus,
              onEdit: closed ? null : onEdit,
              onDelete: closed
                  ? null
                  : (message) => chat.mutateMessage(outingId, message.id),
              onRetry: closed ? null : chat.retryMessage,
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              loadingOlder: chat.isLoadingOlder(outingId),
              voicePlayer: voicePlayer,
              voiceUploadProgressFor: chat.voiceUploadProgressFor,
              onLoadOlder: chat.hasOlder(outingId)
                  ? () => chat.loadOlder(outingId)
                  : null,
            ),
    );
  }
}
