import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_player.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_mention_picker.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_timeline.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

/// Composes the message timeline and floating @mention picker overlay.
class OutingChatBody extends StatelessWidget {
  const OutingChatBody({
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
    required this.showMentions,
    required this.mentionSessionId,
    required this.mentionCandidates,
    required this.emptyMentionLabel,
    required this.loadingParticipants,
    required this.participantsError,
    required this.showSearch,
    required this.mentionSearchQuery,
    required this.onRetryParticipants,
    required this.onSearchChanged,
    required this.onCloseMentions,
    required this.onSelectMention,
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
  final bool showMentions;
  final int mentionSessionId;
  final List<GroupMember> mentionCandidates;
  final String emptyMentionLabel;
  final bool loadingParticipants;
  final String? participantsError;
  final bool showSearch;
  final String mentionSearchQuery;
  final VoidCallback onRetryParticipants;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCloseMentions;
  final ValueChanged<GroupMember> onSelectMention;
  final ChatVoicePlayer? voicePlayer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            Column(
              children: [
                OutingChatTimeline(
                  outingId: outingId,
                  chat: chat,
                  messages: messages,
                  members: members,
                  closed: closed,
                  currentUserId: currentUserId,
                  currentUserName: currentUserName,
                  highlightedMessageId: highlightedMessageId,
                  onVisibleMessage: onVisibleMessage,
                  onVisibleMessages: onVisibleMessages,
                  onEdit: onEdit,
                  onReply: onReply,
                  onTapReplyTarget: onTapReplyTarget,
                  onTapStatus: onTapStatus,
                  voicePlayer: voicePlayer,
                ),
              ],
            ),
            if (showMentions) ...[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: onCloseMentions,
                  child: const SizedBox.expand(),
                ),
              ),
              PositionedDirectional(
                start: AppSpacing.compact,
                end: AppSpacing.compact,
                bottom: AppSpacing.sm,
                child: OutingChatMentionPicker(
                  key: ValueKey('mention_picker_$mentionSessionId'),
                  members: mentionCandidates,
                  title: l10n.mentionSomeone,
                  emptyLabel: emptyMentionLabel,
                  isLoading: loadingParticipants,
                  loadingLabel: l10n.mentionLoadingParticipants,
                  errorMessage: participantsError,
                  onRetry: onRetryParticipants,
                  showSearch: showSearch,
                  searchHint: l10n.mentionSearchHint,
                  searchQuery: mentionSearchQuery,
                  onSearchChanged: onSearchChanged,
                  onClose: onCloseMentions,
                  maxHeight: (constraints.maxHeight - AppSpacing.md).clamp(
                    0.0,
                    260.0,
                  ),
                  onSelected: onSelectMention,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
