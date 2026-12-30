import 'package:flutter/material.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/utils/viewport_visibility.dart';
import 'package:yalla_5roga/core/theme/app_motion.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_player.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/message_bubble.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/chat_date_separator.dart';

class OutingChatMessageList extends StatefulWidget {
  const OutingChatMessageList({
    super.key,
    required this.messages,
    required this.members,
    this.currentUserId,
    this.currentUserName,
    this.onLoadOlder,
    this.loadingOlder = false,
    this.onEdit,
    this.onDelete,
    this.onRetry,
    this.onReply,
    this.onTapReplyTarget,
    this.onTapStatus,
    this.highlightedMessageId,
    this.onVisibleMessage,
    this.onVisibleMessages,
    this.voicePlayer,
    this.voiceUploadProgressFor,
  });
  final List<ChatMessage> messages;
  final List<GroupMember> members;
  final String? currentUserId;
  final String? currentUserName;
  final VoidCallback? onLoadOlder;
  final bool loadingOlder;
  final ValueChanged<ChatMessage>? onEdit,
      onDelete,
      onRetry,
      onReply,
      onTapStatus;
  final ValueChanged<String>? onTapReplyTarget;
  final String? highlightedMessageId;
  final bool Function(ChatMessage)? onVisibleMessage;
  final void Function(List<ChatMessage>)? onVisibleMessages;
  final ChatVoicePlayer? voicePlayer;
  final MediaUploadProgress? Function(String? clientMessageId)?
  voiceUploadProgressFor;
  @override
  State<OutingChatMessageList> createState() => _OutingChatMessageListState();
}

class _OutingChatMessageListState extends State<OutingChatMessageList> {
  final _scroll = ScrollController();
  String? _insertedId;
  final _targetKey = GlobalKey();
  String? _focusedId;
  bool _seeking = false;
  bool _checkQueued = false;
  ChatMessage? _lastReported;
  final _laidOut = <String, BuildContext>{};

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scheduleVisibilityCheck);
  }

  void _scheduleVisibilityCheck() {
    if (_checkQueued ||
        (widget.onVisibleMessage == null && widget.onVisibleMessages == null)) {
      return;
    }
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (!mounted || _seeking) return;
      _laidOut.removeWhere((_, context) => !context.mounted);
      final visibleIncoming = <ChatMessage>[];
      ChatMessage? newestVisible;
      for (final message in widget.messages.reversed) {
        if (message.sentAt == null ||
            message.id.startsWith('local_') ||
            message.isDeleted ||
            message.senderId == widget.currentUserId) {
          continue;
        }
        if (intersectsViewport(_laidOut[message.id])) {
          newestVisible ??= message;
          visibleIncoming.add(message);
        }
      }
      if (visibleIncoming.isNotEmpty) {
        widget.onVisibleMessages?.call(visibleIncoming);
      }
      if (newestVisible != null && widget.onVisibleMessage != null) {
        final previous = _lastReported;
        final isNewer =
            previous == null ||
            newestVisible.sentAt!.compareTo(previous.sentAt!) > 0 ||
            (newestVisible.sentAt!.compareTo(previous.sentAt!) == 0 &&
                newestVisible.id.compareTo(previous.id) > 0);
        if (isNewer && widget.onVisibleMessage?.call(newestVisible) == true) {
          _lastReported = newestVisible;
        }
      }
    });
  }

  void _seekTarget() {
    final target = widget.highlightedMessageId;
    if (_seeking ||
        target == null ||
        _focusedId == target ||
        !widget.messages.any((m) => m.id == target)) {
      return;
    }
    _seeking = true;
    var steps = 0;
    void seek() {
      if (!mounted || !_scroll.hasClients) {
        _seeking = false;
        return;
      }
      final targetContext = _targetKey.currentContext;
      if (targetContext != null) {
        _focusedId = target;
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.5,
          duration: AppMotion.of(context, AppMotion.standard),
        ).whenComplete(() {
          if (!mounted) return;
          _seeking = false;
          _scheduleVisibilityCheck();
          WidgetsBinding.instance.ensureVisualUpdate();
        });
        return;
      }
      final next = (_scroll.offset + _scroll.position.viewportDimension).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if (++steps > 100 || next == _scroll.offset) {
        _seeking = false;
        return;
      }
      _scroll.jumpTo(next);
      WidgetsBinding.instance.addPostFrameCallback((_) => seek());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => seek());
  }

  @override
  void didUpdateWidget(covariant OutingChatMessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlightedMessageId != oldWidget.highlightedMessageId) {
      _focusedId = null;
    }
    final last = widget.messages.lastOrNull;
    if (last != null && last.id != oldWidget.messages.lastOrNull?.id) {
      _insertedId = last.id;
      if (_scroll.hasClients &&
          (_scroll.offset < 100 || last.senderId == widget.currentUserId)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) {
            _scroll.animateTo(
              0,
              duration: AppMotion.of(context, AppMotion.standard),
              curve: AppMotion.enter,
            );
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    final x = a.toLocal(), y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  @override
  Widget build(BuildContext context) {
    _seekTarget();
    _scheduleVisibilityCheck();
    final byId = {for (final member in widget.members) member.id: member};
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: Responsive.pagePadding(),
      itemCount: widget.messages.length + (widget.onLoadOlder == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == widget.messages.length) {
          return TextButton(
            onPressed: widget.loadingOlder ? null : widget.onLoadOlder,
            child: widget.loadingOlder
                ? const CircularProgressIndicator.adaptive()
                : Text(context.l10n.olderChatMessages),
          );
        }
        final position = widget.messages.length - 1 - index;
        final message = widget.messages[position];
        final previous = position > 0 ? widget.messages[position - 1] : null;
        final sameDay = _sameDay(message.sentAt, previous?.sentAt);
        final grouped =
            sameDay &&
            previous?.senderId == message.senderId &&
            message.sentAt!.difference(previous!.sentAt!).inMinutes.abs() < 5;
        final mine =
            widget.currentUserId != null &&
            message.senderId == widget.currentUserId;
        final member = byId[message.senderId];
        final currentName = widget.currentUserName?.trim();
        final name = mine && currentName?.isNotEmpty == true
            ? currentName!
            : message.sender.trim().isNotEmpty
            ? message.sender.trim()
            : member != null
            ? MemberDisplayName.resolve(member)
            : context.l10n.chatUnknownSender;
        final mutable =
            mine && !message.isDeleted && !message.id.startsWith('local_');
        final bubble = MessageBubble(
          highlighted: message.id == widget.highlightedMessageId,
          message: message,
          name: mine ? '$name (${context.l10n.you})' : name,
          mine: mine,
          grouped: grouped,
          currentUserId: widget.currentUserId,
          members: widget.members,
          voicePlayer: widget.voicePlayer,
          voiceUploadProgress: message.isVoice
              ? widget.voiceUploadProgressFor?.call(message.clientMessageId)
              : null,
          onReply: !message.isDeleted && widget.onReply != null
              ? () => widget.onReply!(message)
              : null,
          onTapReplyTarget: widget.onTapReplyTarget,
          onTapStatus: mutable && widget.onTapStatus != null
              ? () => widget.onTapStatus!(message)
              : null,
          onEdit: mutable && !message.isVoice && widget.onEdit != null
              ? () => widget.onEdit!(message)
              : null,
          onDelete: mutable && widget.onDelete != null
              ? () => widget.onDelete!(message)
              : null,
          onRetry:
              mine &&
                  message.deliveryStatus == MessageDeliveryStatus.failed &&
                  widget.onRetry != null
              ? () => widget.onRetry!(message)
              : null,
        );
        return Column(
          key: message.id == widget.highlightedMessageId
              ? _targetKey
              : ValueKey(message.id),
          children: [
            if (!sameDay && message.sentAt != null)
              ChatDateSeparator(date: message.sentAt!),
            TweenAnimationBuilder<double>(
              key: ValueKey('insert-${message.id}'),
              tween: Tween(begin: message.id == _insertedId ? 0 : 1, end: 1),
              duration: AppMotion.of(context, AppMotion.standard),
              builder: (context, value, child) =>
                  Opacity(opacity: value, child: child),
              child: Builder(
                builder: (bubbleContext) {
                  _laidOut[message.id] = bubbleContext;
                  _scheduleVisibilityCheck();
                  return bubble;
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
