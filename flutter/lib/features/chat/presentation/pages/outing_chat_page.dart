import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_composer.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_mention_picker.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_timeline.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_connection_status.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_mentions.dart';

class OutingChatPage extends StatefulWidget {
  const OutingChatPage({super.key, required this.event, this.messageId});

  final HeroSlide event;
  final String? messageId;

  @override
  State<OutingChatPage> createState() => _OutingChatPageState();
}

class _OutingChatPageState extends State<OutingChatPage>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  /// Query after `@` while mentioning; null when the picker is hidden.
  final _selectedMentions = <ChatMentionSpan>[];
  String _previousText = '';
  String? _mentionQuery;
  int? _mentionStart;
  var _ignoreMentionUpdates = false;
  Timer? _closeTimer;
  ChatMessage? _editing;
  Timer? _editExpiryTimer;
  DateTime? _scheduledClose;
  OutingChatProvider? _chat;
  OutingsProvider? _outings;
  bool _subscribed = false;
  String? _readingAs;
  bool _targetResolved = false;
  Animation<double>? _routeAnimation;

  void _routeStatus(AnimationStatus status) {
    if (mounted && status == AnimationStatus.completed) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted && state == AppLifecycleState.resumed) setState(() {});
  }

  bool _recordVisibleMessage(ChatMessage message) {
    if (!mounted ||
        !_subscribed ||
        !_targetResolved ||
        _readingAs == null ||
        _readingAs != context.read<AuthProvider>().user?.id ||
        ModalRoute.isCurrentOf(context) == false ||
        _routeAnimation?.status == AnimationStatus.forward ||
        _outings?.isUnavailable(_outingId) == true ||
        (WidgetsBinding.instance.lifecycleState != null &&
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed)) {
      return false;
    }
    unawaited(
      context.read<GroupsProvider>().recordActivityView(
        GroupActivityView(
          kind: GroupActivityKind.chat,
          outingId: _outingId,
          groupId: _liveOuting(_outings!).groupId,
          messageId: message.id,
          sentAt: message.sentAt,
        ),
      ),
    );
    return true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (!identical(animation, _routeAnimation)) {
      _routeAnimation?.removeStatusListener(_routeStatus);
      _routeAnimation = animation;
      animation?.addStatusListener(_routeStatus);
    }
    final visible = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || visible != (ModalRoute.isCurrentOf(context) ?? true)) {
        return;
      }
      if (visible && !_subscribed) {
        unawaited(_openChat());
      } else if (!visible && _subscribed) {
        _subscribed = false;
        unawaited(_chat?.unsubscribe(_outingId));
      }
    });
  }

  Future<void> _openChat() async {
    _subscribed = true;
    _chat = context.read<OutingChatProvider>();
    final groups = context.read<GroupsProvider>();
    final userId = context.read<AuthProvider>().user?.id;
    _readingAs = userId;
    unawaited(_outings!.refreshLifecycle(outingId: _outingId));
    await _chat!.subscribe(_outingId, userId: userId);
    if (!mounted || !_subscribed) return;
    if (widget.messageId != null) {
      final available = await _chat!.focusMessage(_outingId, widget.messageId!);
      if (!mounted || !_subscribed) return;
      if (!available) {
        AppSnackBar.showError(context.l10n.notificationTargetUnavailable);
      }
    }
    _targetResolved = true;
    if (mounted) setState(() {});
    final groupId = widget.event.groupId;
    if (groupId != null && groupId.isNotEmpty) {
      await groups.ensureGroupLoaded(groupId);
    }
    if (mounted) {
      _scheduleCloseCheck();
      setState(() {});
    }
  }

  String get _outingId => widget.event.id;

  @override
  void initState() {
    super.initState();
    _targetResolved = widget.messageId == null;
    WidgetsBinding.instance.addObserver(this);
    _outings = context.read<OutingsProvider>()..openOuting(_outingId);
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeAnimation?.removeStatusListener(_routeStatus);
    _outings?.closeOuting(_outingId);
    _closeTimer?.cancel();
    _editExpiryTimer?.cancel();
    // Fire-and-forget leave; provider outlives this page.
    final chat = _chat;
    if (chat != null && _subscribed) {
      _subscribed = false;
      unawaited(chat.unsubscribe(_outingId));
    }
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scheduleCloseCheck() {
    final outing =
        context.read<OutingsProvider>().findById(_outingId) ?? widget.event;
    final closesAt = outing.chatClosesAt;
    if (closesAt == _scheduledClose) return;
    _scheduledClose = closesAt;
    _closeTimer?.cancel();
    if (closesAt == null) return;
    final delay = closesAt.difference(DateTime.now());
    if (delay.isNegative) return;
    _closeTimer = Timer(delay, () {
      if (mounted) setState(() {});
    });
  }

  void _onTextChanged() {
    final next = _controller.text;
    if (next != _previousText) {
      final retained = retainChatMentions(
        _previousText,
        next,
        _selectedMentions,
      );
      _selectedMentions
        ..clear()
        ..addAll(retained);
      _previousText = next;
    }
    if (_ignoreMentionUpdates) return;

    final text = _controller.text;
    final selection = _controller.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      _clearMention();
      return;
    }

    final mention = chatMentionAt(text, selection.baseOffset);
    if (mention == null) {
      _clearMention();
      return;
    }
    setState(() {
      _mentionStart = mention.start;
      _mentionQuery = mention.query;
    });
  }

  void _clearMention() {
    if (_mentionQuery == null && _mentionStart == null) return;
    setState(() {
      _mentionQuery = null;
      _mentionStart = null;
    });
  }

  void _insertMentionToken(String token) {
    final start = _mentionStart;
    if (start == null) return;
    final text = _controller.text;
    final cursor = _controller.selection.baseOffset.clamp(0, text.length);
    final mention = '@$token ';
    final next = text.replaceRange(start, cursor, mention);

    _ignoreMentionUpdates = true;
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + mention.length),
    );
    setState(() {
      _mentionQuery = null;
      _mentionStart = null;
      _ignoreMentionUpdates = false;
    });
    _focusNode.requestFocus();
  }

  void _insertMention(GroupMember member) {
    final name = MemberDisplayName.resolve(member);
    final start = _mentionStart;
    if (start == null) return;
    _insertMentionToken(name);
    _selectedMentions.add((
      start: start,
      end: start + name.length + 1,
      id: member.id,
      name: name,
    ));
  }

  void _insertMentionAll() {
    _insertMentionToken(outingChatMentionAllToken);
  }

  Future<void> _send() async {
    final draft = _controller.value;
    final outing =
        context.read<OutingsProvider>().findById(_outingId) ?? widget.event;
    if (outing.isChatClosed || draft.text.trim().isEmpty) return;
    final text = encodeChatMentions(draft.text, _selectedMentions);
    final user = context.read<AuthProvider>().user;
    if (user == null) return;
    final editing = _editing;
    if (editing != null && !editing.canEditAt(DateTime.now())) {
      _cancelEdit();
      AppSnackBar.showError(context.l10n.messageEditExpired);
      return;
    }
    final sent = editing != null
        ? await context.read<OutingChatProvider>().mutateMessage(
            _outingId,
            editing.id,
            text: text,
          )
        : await context.read<OutingChatProvider>().sendMessage(
            outingId: _outingId,
            text: text,
            senderId: user.id,
            senderName: user.name,
            avatar: user.imageUrl,
          );
    if (!sent || !mounted || _controller.value != draft) return;
    _editExpiryTimer?.cancel();
    setState(() => _editing = null);
    _controller.clear();
    _selectedMentions.clear();
    _clearMention();
  }

  void _cancelEdit() {
    _editExpiryTimer?.cancel();
    setState(() => _editing = null);
    _controller.clear();
    _selectedMentions.clear();
    _clearMention();
  }

  void _startMention() {
    final text = _controller.text;
    final selection = _controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final prefix = start > 0 && !RegExp(r'\s').hasMatch(text[start - 1])
        ? ' @'
        : '@';
    _controller.value = TextEditingValue(
      text: text.replaceRange(start, end, prefix),
      selection: TextSelection.collapsed(offset: start + prefix.length),
    );
    _focusNode.requestFocus();
  }

  void _edit(ChatMessage message) {
    final userId = context.read<AuthProvider>().user?.id;
    if (message.senderId != userId || !message.canEditAt(DateTime.now())) {
      AppSnackBar.showError(context.l10n.messageEditExpired);
      return;
    }
    _editExpiryTimer?.cancel();
    _editExpiryTimer = Timer(
      message.editDeadline!.difference(DateTime.now()),
      () {
        if (!mounted || _editing?.id != message.id) return;
        _cancelEdit();
        AppSnackBar.showError(context.l10n.messageEditExpired);
      },
    );
    _selectedMentions.clear();
    // Keep the stable IDs while presenting readable mention labels for editing.
    var text = message.text;
    final matches = RegExp(r'<@([^|<>]+)\|([^<>]*)>').allMatches(text).toList();
    for (final match in matches.reversed) {
      final name = Uri.decodeComponent(match[2]!);
      text = text.replaceRange(match.start, match.end, '@$name');
    }
    _controller.text = text;
    _selectedMentions.clear();
    var offset = 0;
    for (final match in matches) {
      final name = Uri.decodeComponent(match[2]!);
      final start = match.start + offset;
      _selectedMentions.add((
        start: start,
        end: start + name.length + 1,
        id: Uri.decodeComponent(match[1]!),
        name: name,
      ));
      offset += name.length + 1 - (match.end - match.start);
    }
    setState(() => _editing = message);
    _controller.selection = TextSelection.collapsed(offset: text.length);
    _focusNode.requestFocus();
  }

  List<GroupMember> _groupMembers(
    GroupsProvider groups,
    OutingsProvider outings,
    Outing outing,
  ) {
    final byId = <String, GroupMember>{};
    void add(GroupMember member) {
      if (member.id.isEmpty) return;
      byId.putIfAbsent(member.id, () => member);
    }

    final groupId = outing.groupId ?? widget.event.groupId;
    if (groupId != null) {
      final group = groups.findById(groupId);
      if (group != null) {
        for (final member in group.members) {
          add(member);
        }
      }
    }
    for (final member in outings.membersForOuting(outing)) {
      add(member);
    }
    for (final guestId in outing.guestIds) {
      final member = groups.memberById(guestId);
      if (member != null) add(member);
    }
    return byId.values.toList();
  }

  Outing _liveOuting(OutingsProvider outings) =>
      outings.findById(_outingId) ?? widget.event;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groups = context.watch<GroupsProvider>();
    final outings = context.watch<OutingsProvider>();
    final chat = context.watch<OutingChatProvider>();
    final outing = _liveOuting(outings);
    final closed = outing.isChatClosed;
    _scheduleCloseCheck();
    final members = _groupMembers(groups, outings, outing);
    final currentUser = context.watch<AuthProvider>().user;
    final currentUserId = currentUser?.id;
    final messages = chat.messagesFor(_outingId);
    final mentionCandidates = closed
        ? const <GroupMember>[]
        : chatMentionCandidates(
            members,
            query: _mentionQuery,
            currentUserId: currentUserId,
          );
    final showMentionAll = !closed && showChatMentionAll(_mentionQuery);
    final showMentions = !closed && _mentionQuery != null;

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppPageBar(title: l10n.outingChat, subtitle: outing.title),
      body: Center(
        child: SizedBox(
          width: Responsive.contentMaxWidth,
          child: Column(
            children: [
              OutingChatConnectionStatus(chat: chat, outingId: _outingId),
              OutingChatTimeline(
                outingId: _outingId,
                chat: chat,
                messages: messages,
                members: members,
                closed: closed,
                currentUserId: currentUserId,
                currentUserName: currentUser?.name,
                highlightedMessageId: widget.messageId,
                onVisibleMessage: _recordVisibleMessage,
                onEdit: _edit,
              ),
              if (showMentions)
                OutingChatMentionPicker(
                  members: mentionCandidates,
                  showMentionAll: showMentionAll,
                  mentionAllLabel: l10n.mentionAllLabel,
                  mentionAllSubtitle: l10n.mentionAll,
                  emptyLabel: l10n.noMembersToMention,
                  title: l10n.mentionSomeone,
                  onSelected: _insertMention,
                  onMentionAll: _insertMentionAll,
                ),
              OutingChatComposer(
                closed: closed,
                controller: _controller,
                focusNode: _focusNode,
                hintText: _editing != null
                    ? l10n.editMessage
                    : l10n.writeMessage,
                busy: chat.isSending(_outingId),
                onMention: closed ? null : _startMention,
                onCancelEdit: _editing == null ? null : _cancelEdit,
                chatClosedLabel: l10n.chatClosed,
                chatClosedHint: l10n.chatCompletionHint,
                onSend: _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
