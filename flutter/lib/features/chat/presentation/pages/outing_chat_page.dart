import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/theme/app_tokens.dart';
import 'package:yalla_5roga/core/utils/extensions.dart';
import 'package:yalla_5roga/core/utils/member_display_name.dart';
import 'package:yalla_5roga/core/widgets/app_page_bar.dart';
import 'package:yalla_5roga/core/widgets/app_snackbar.dart';
import 'package:yalla_5roga/features/auth/presentation/providers/auth_provider.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_mentions.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_typing.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/outing_chat_provider.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_composer.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_connection_status.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_mention_picker.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_timeline.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/presentation/providers/outings_provider.dart';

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

  final _selectedMentions = <ChatMentionSpan>[];
  TextEditingValue _previousValue = TextEditingValue.empty;
  String? _mentionQuery;
  int? _mentionStart;
  bool _mentionMenuFromButton = false;
  String _mentionSearchQuery = '';
  int _mentionSessionId = 0;
  bool _loadingParticipants = false;
  String? _participantsError;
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

  String get _outingId => widget.event.id;

  void _routeStatus(AnimationStatus status) {
    if (mounted && status == AnimationStatus.completed) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      setState(() {});
    } else {
      _chat?.stopTyping(_outingId);
    }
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
        _closeMentionMenu();
        _chat?.stopTyping(_outingId);
        unawaited(_chat?.unsubscribe(_outingId));
      }
    });
  }

  @override
  void didUpdateWidget(covariant OutingChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.id == widget.event.id) return;
    _closeMentionMenu();
    _editExpiryTimer?.cancel();
    _closeTimer?.cancel();
    _scheduledClose = null;
    _editing = null;
    _selectedMentions.clear();
    _ignoreMentionUpdates = true;
    _controller.clear();
    _previousValue = TextEditingValue.empty;
    _ignoreMentionUpdates = false;
    _outings?.closeOuting(oldWidget.event.id);
    if (_subscribed) {
      _subscribed = false;
      _chat?.stopTyping(oldWidget.event.id);
      unawaited(_chat?.unsubscribe(oldWidget.event.id));
    }
    _outings?.openOuting(_outingId);
    _targetResolved = widget.messageId == null;
    unawaited(_openChat());
  }

  Future<void> _loadParticipants({bool forceRefresh = false}) async {
    if (!mounted) return;
    final outingId = _outingId;
    final outings = _outings ?? context.read<OutingsProvider>();
    final groups = context.read<GroupsProvider>();
    final groupId = widget.event.groupId ?? _liveOuting(outings).groupId;
    setState(() {
      _loadingParticipants = true;
      _participantsError = null;
    });
    await outings.refreshLifecycle(
      outingId: outingId,
      forceRefresh: forceRefresh,
    );
    if (groupId != null && groupId.isNotEmpty) {
      await groups.ensureGroupLoaded(groupId, forceRefresh: forceRefresh);
    }
    if (!mounted || outingId != _outingId) return;
    final hasRoster = outings.membersForOuting(_liveOuting(outings)).isNotEmpty;
    final hasError =
        !hasRoster &&
        (outings.errorMessage != null ||
            (groupId != null &&
                groupId.isNotEmpty &&
                groups.errorMessage != null));
    setState(() {
      _loadingParticipants = false;
      _participantsError = hasError
          ? context.l10n.mentionParticipantsError
          : null;
    });
  }

  Future<void> _openChat() async {
    final outingId = _outingId;
    _subscribed = true;
    _chat = context.read<OutingChatProvider>();
    final userId = context.read<AuthProvider>().user?.id;
    _readingAs = userId;
    final participantsFuture = _loadParticipants();
    await _chat!.subscribe(outingId, userId: userId);
    if (!mounted || !_subscribed || outingId != _outingId) return;
    if (widget.messageId != null) {
      final available = await _chat!.focusMessage(outingId, widget.messageId!);
      if (!mounted || !_subscribed || outingId != _outingId) return;
      if (!available) {
        AppSnackBar.showError(context.l10n.notificationTargetUnavailable);
      }
    }
    _targetResolved = true;
    if (mounted) setState(() {});
    await participantsFuture;
    if (mounted && outingId == _outingId) {
      _scheduleCloseCheck();
      setState(() {});
    }
  }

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
    // Fire-and-forget leave; provider outlives this page and emits typing stop.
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
      if (mounted) {
        _chat?.stopTyping(_outingId);
        _closeMentionMenu();
        setState(() {});
      }
    });
  }

  void _onTextChanged() {
    final next = _controller.value;
    if (next.text != _previousValue.text) {
      final retained = retainChatMentions(
        _previousValue.text,
        next.text,
        _selectedMentions,
        previousCursor: _previousValue.selection.isValid
            ? _previousValue.selection.start
            : null,
        nextCursor: next.selection.isValid ? next.selection.end : null,
      );
      _selectedMentions
        ..clear()
        ..addAll(retained);
    }
    _previousValue = next;

    if (_ignoreMentionUpdates) return;

    final outing = _outings?.findById(_outingId) ?? widget.event;
    if (!outing.isChatClosed) {
      _chat?.notifyTyping(_outingId, next.text);
    }

    final selection = next.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      if (!_mentionMenuFromButton) _clearInlineMention();
      return;
    }

    final mention = chatMentionAt(next.text, selection.baseOffset);
    if (mention == null) {
      if (!_mentionMenuFromButton) _clearInlineMention();
      return;
    }
    setState(() {
      _mentionMenuFromButton = false;
      _mentionStart = mention.start;
      _mentionQuery = mention.query;
    });
  }

  void _clearInlineMention() {
    if (_mentionQuery == null && _mentionStart == null) return;
    setState(() {
      _mentionQuery = null;
      _mentionStart = null;
    });
  }

  void _closeMentionMenu() {
    if (!_mentionMenuFromButton &&
        _mentionQuery == null &&
        _mentionStart == null &&
        _mentionSearchQuery.isEmpty) {
      return;
    }
    setState(() {
      _mentionMenuFromButton = false;
      _mentionQuery = null;
      _mentionStart = null;
      _mentionSearchQuery = '';
    });
  }

  void _toggleMentionMenu() {
    final outing =
        context.read<OutingsProvider>().findById(_outingId) ?? widget.event;
    if (outing.isChatClosed) return;
    if (_mentionMenuFromButton || _mentionQuery != null) {
      _closeMentionMenu();
      return;
    }
    setState(() {
      _mentionMenuFromButton = true;
      _mentionQuery = null;
      _mentionStart = null;
      _mentionSearchQuery = '';
      _mentionSessionId++;
    });
    final groups = context.read<GroupsProvider>();
    final outings = context.read<OutingsProvider>();
    if (_eligibleParticipants(groups, outings, outing).isEmpty &&
        !_loadingParticipants) {
      unawaited(_loadParticipants(forceRefresh: true));
    }
  }

  void _insertMention(GroupMember member) {
    final name = MemberDisplayName.resolve(member);
    final text = _controller.text;
    final selection = _controller.selection;
    final int replaceStart;
    final int replaceEnd;
    if (_mentionStart != null) {
      replaceStart = _mentionStart!;
      replaceEnd = selection.isValid
          ? selection.baseOffset.clamp(replaceStart, text.length)
          : text.length;
    } else {
      replaceStart = selection.isValid ? selection.start : text.length;
      replaceEnd = selection.isValid ? selection.end : text.length;
    }
    final result = insertChatMention(
      text: text,
      replaceStart: replaceStart,
      replaceEnd: replaceEnd,
      memberId: member.id,
      displayName: name,
      existingMentions: _selectedMentions,
    );

    _ignoreMentionUpdates = true;
    _selectedMentions
      ..clear()
      ..addAll(result.mentions);
    final nextValue = TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.cursor),
    );
    _controller.value = nextValue;
    _previousValue = nextValue;
    setState(() {
      _mentionMenuFromButton = false;
      _mentionQuery = null;
      _mentionStart = null;
      _mentionSearchQuery = '';
      _ignoreMentionUpdates = false;
    });
    _chat?.notifyTyping(_outingId, result.text);
    _focusNode.requestFocus();
  }

  Future<void> _send() async {
    final draft = _controller.value;
    final outing =
        context.read<OutingsProvider>().findById(_outingId) ?? widget.event;
    if (outing.isChatClosed || draft.text.trim().isEmpty) return;
    _chat?.stopTyping(_outingId);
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
    _ignoreMentionUpdates = true;
    _controller.clear();
    _previousValue = TextEditingValue.empty;
    _selectedMentions.clear();
    _ignoreMentionUpdates = false;
    _closeMentionMenu();
  }

  void _cancelEdit() {
    _editExpiryTimer?.cancel();
    _chat?.stopTyping(_outingId);
    setState(() => _editing = null);
    _ignoreMentionUpdates = true;
    _controller.clear();
    _previousValue = TextEditingValue.empty;
    _selectedMentions.clear();
    _ignoreMentionUpdates = false;
    _closeMentionMenu();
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
    final groups = context.read<GroupsProvider>();
    final outings = context.read<OutingsProvider>();
    final members = _eligibleParticipants(
      groups,
      outings,
      _liveOuting(outings),
    );
    final decoded = decodeChatMessageMentions(message.text, members);
    _ignoreMentionUpdates = true;
    _selectedMentions
      ..clear()
      ..addAll(decoded.mentions);
    final nextValue = TextEditingValue(
      text: decoded.text,
      selection: TextSelection.collapsed(offset: decoded.text.length),
    );
    _controller.value = nextValue;
    _previousValue = nextValue;
    _ignoreMentionUpdates = false;
    _closeMentionMenu();
    setState(() => _editing = message);
    _focusNode.requestFocus();
  }

  List<GroupMember> _eligibleParticipants(
    GroupsProvider groups,
    OutingsProvider outings,
    Outing outing,
  ) {
    final groupId = outing.groupId ?? widget.event.groupId;
    final group = groupId == null ? null : groups.findById(groupId);
    final groupById = {
      if (group != null)
        for (final member in group.members) member.id: member,
    };

    GroupMember enrich(GroupMember member) {
      final known = groupById[member.id] ?? groups.memberById(member.id);
      if (known == null) return member;
      return member.copyWith(
        avatar: member.avatar.isNotEmpty ? member.avatar : known.avatar,
        phone: member.phone ?? known.phone,
      );
    }

    final roster = outings.membersForOuting(outing);
    if (roster.isNotEmpty) {
      final byId = <String, GroupMember>{};
      for (final member in roster) {
        if (member.id.isEmpty || member.isPending) continue;
        byId.putIfAbsent(member.id, () => enrich(member));
      }
      return byId.values.toList();
    }

    final fallback = <String, GroupMember>{};
    void add(GroupMember member) {
      if (member.id.isEmpty || member.isPending) return;
      fallback.putIfAbsent(member.id, () => enrich(member));
    }

    if (group != null) {
      for (final member in group.members) {
        add(member);
      }
    }
    for (final guest in outings.guestsFor(_outingId)) {
      add(guest);
    }
    for (final guestId in outing.guestIds) {
      final member = groups.memberById(guestId);
      if (member != null) add(member);
    }
    return fallback.values.toList();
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
    final members = _eligibleParticipants(groups, outings, outing);
    final membersById = {for (final member in members) member.id: member};
    final currentUser = context.watch<AuthProvider>().user;
    final currentUserId = currentUser?.id;
    final messages = chat.messagesFor(_outingId);

    final typingUsers = chat.typingUsersFor(_outingId);
    final typingNames = [
      for (final typingUser in typingUsers)
        membersById[typingUser.userId] != null
            ? MemberDisplayName.resolve(membersById[typingUser.userId]!)
            : typingUser.displayName,
    ];
    final typingText = formatTypingIndicator(l10n, typingNames);

    final allEligibleExcludingSelf = chatMentionCandidates(
      members,
      query: '',
      currentUserId: currentUserId,
    );
    final showMentions =
        !closed && (_mentionMenuFromButton || _mentionQuery != null);
    final activeQuery = _mentionMenuFromButton
        ? _mentionSearchQuery
        : _mentionQuery;
    final mentionCandidates = showMentions
        ? chatMentionCandidates(
            members,
            query: activeQuery,
            currentUserId: currentUserId,
          )
        : const <GroupMember>[];
    final showSearch =
        _mentionMenuFromButton && allEligibleExcludingSelf.length >= 6;
    final emptyMentionLabel =
        activeQuery != null && activeQuery.trim().isNotEmpty
        ? l10n.mentionNoMatches
        : l10n.mentionEmptyParticipants;

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppPageBar(
        backBackground: context.colors.primary,
        backForeground: context.colors.onPrimary,
        title: l10n.outingChat,
        subtitle: outing.title,
        status: typingText == null
            ? null
            : Semantics(
                liveRegion: true,
                child: Text(
                  typingText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.palette.brandStrong,
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
      ),
      body: Center(
        child: SizedBox(
          width: Responsive.contentMaxWidth,
          child: Column(
            children: [
              OutingChatConnectionStatus(chat: chat, outingId: _outingId),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      Column(
                        children: [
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
                        ],
                      ),
                      if (showMentions) ...[
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: _closeMentionMenu,
                            child: const SizedBox.expand(),
                          ),
                        ),
                        PositionedDirectional(
                          start: AppSpacing.compact,
                          end: AppSpacing.compact,
                          bottom: AppSpacing.sm,
                          child: OutingChatMentionPicker(
                            key: ValueKey('mention_picker_$_mentionSessionId'),
                            members: mentionCandidates,
                            title: l10n.mentionSomeone,
                            emptyLabel: emptyMentionLabel,
                            isLoading: _loadingParticipants,
                            loadingLabel: l10n.mentionLoadingParticipants,
                            errorMessage: _participantsError,
                            onRetry: () =>
                                _loadParticipants(forceRefresh: true),
                            showSearch: showSearch,
                            searchHint: l10n.mentionSearchHint,
                            searchQuery: _mentionSearchQuery,
                            onSearchChanged: (query) =>
                                setState(() => _mentionSearchQuery = query),
                            onClose: _closeMentionMenu,
                            maxHeight: (constraints.maxHeight - AppSpacing.md)
                                .clamp(0.0, 260.0),
                            onSelected: _insertMention,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              OutingChatComposer(
                closed: closed,
                controller: _controller,
                focusNode: _focusNode,
                hintText: _editing != null
                    ? l10n.editMessage
                    : l10n.writeMessage,
                busy: chat.isSending(_outingId),
                mentionMenuOpen: showMentions,
                onMention: closed ? null : _toggleMentionMenu,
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
