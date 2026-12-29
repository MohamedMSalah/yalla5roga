import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/app_error_feedback.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/media/media_reference.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';
import 'package:yalla_5roga/core/utils/client_uuid.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/chat/domain/outing_chat_message_merge.dart';
import 'package:yalla_5roga/features/chat/domain/repositories/outing_chat_repository.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_typing.dart';

export 'package:yalla_5roga/features/chat/presentation/providers/chat_typing.dart'
    show TypingParticipant;

class OutingChatProvider extends ChangeNotifier {
  OutingChatProvider({
    required this.repository,
    OutingChatSocketClient? socketClient,
    this._mediaUploads,
    Stream<ChatMessage>? sendUpdates,
    this.onQueued,
    this.persistLiveMessage,
    Duration typingEmitInterval = const Duration(seconds: 2),
    Duration typingInactivityTimeout = const Duration(seconds: 3),
    Duration typingRemoteExpiry = const Duration(seconds: 5),
    void Function(String outingId, bool isTyping)? emitTypingOverride,
    this._emitRecordingOverride,
  }) : _socket = socketClient {
    _typing = ChatTypingController(
      emitInterval: typingEmitInterval,
      inactivityTimeout: typingInactivityTimeout,
      remoteExpiry: typingRemoteExpiry,
      onEmit:
          emitTypingOverride ??
          (outingId, isTyping) =>
              _socket?.emitTyping(outingId: outingId, isTyping: isTyping),
      onChanged: notifyListeners,
    );
    _sendSub = sendUpdates?.listen(_applyLiveMessage);
  }

  final OutingChatRepository repository;
  final OutingChatSocketClient? _socket;
  final MediaUploadService? _mediaUploads;
  late final void Function(String outingId, bool isRecording)?
  _emitRecordingOverride;
  final VoidCallback? onQueued;
  final Future<void> Function(ChatMessage)? persistLiveMessage;
  StreamSubscription<ChatMessage>? _sendSub;

  StreamSubscription<ChatMessage>? _messageSub;
  StreamSubscription<OutingChatTypingSocketEvent>? _typingSub;
  StreamSubscription<OutingChatRecordingSocketEvent>? _recordingSub;
  StreamSubscription<bool>? _connectionSub;
  late final ChatTypingController _typing;
  final _recordingRemote =
      <String, Map<String, ({String displayName, Timer timer})>>{};

  var _messages = <String, List<ChatMessage>>{};
  var _loading = <String, bool>{};
  var _loaded = <String, bool>{};
  final _loadingOlder = <String>{};
  final _pendingForceRefresh = <String>{};
  final _liveDuringLoad = <String, List<ChatMessage>>{};
  final _voiceUploadProgress = <String, MediaUploadProgress>{};
  var _generation = 0;
  var _disposed = false;
  var _sending = <String, bool>{};
  var _unread = <String, int>{};
  final _activeOutings = <String, int>{};
  String? _currentUserId;
  int _unreadChatCount = 0;
  String? _errorMessage;

  int get unreadChatCount => _unreadChatCount;

  bool get isInitialLoading => false;

  String? get errorMessage => _errorMessage;

  bool get isSocketConnected => _socket?.isConnected ?? false;
  bool get isReconnecting => _socket?.isReconnecting ?? false;
  bool isRoomConnected(String id) => _socket?.isRoomConnected(id) ?? false;
  bool isRoomReconnecting(String id) =>
      _socket?.isRoomReconnecting(id) ?? false;

  int unreadFor(String outingId) => _unread[outingId] ?? 0;

  MediaUploadProgress? voiceUploadProgressFor(String? clientMessageId) =>
      clientMessageId == null ? null : _voiceUploadProgress[clientMessageId];

  Future<bool> focusMessage(String outingId, String messageId) async {
    final generation = _generation;
    final result = await repository.getMessage(outingId, messageId);
    if (generation != _generation) return false;
    return result.fold(
      (failure) {
        AppErrorFeedback.report(failure, kind: AppErrorKind.load);
        return false;
      },
      (message) {
        if (message.isDeleted) return false;
        _mergeMessages(outingId, [message]);
        notifyListeners();
        return true;
      },
    );
  }

  List<ChatMessage> messagesFor(String outingId) =>
      List.unmodifiable(_messages[outingId] ?? const []);

  bool isLoading(String outingId) => _loading[outingId] ?? false;

  bool hasLoaded(String outingId) => _loaded[outingId] ?? false;

  bool isSending(String outingId) => _sending[outingId] ?? false;

  bool isInitialLoadingFor(String outingId) =>
      isLoading(outingId) &&
      messagesFor(outingId).isEmpty &&
      !hasLoaded(outingId);

  bool get canUploadVoice => _mediaUploads != null;

  List<TypingParticipant> typingUsersFor(String outingId) =>
      _typing.typingUsersFor(outingId, excludeUserId: _currentUserId);

  List<TypingParticipant> recordingUsersFor(String outingId) {
    final map = _recordingRemote[outingId];
    if (map == null || map.isEmpty) return const [];
    return List.unmodifiable([
      for (final entry in map.entries)
        if (_currentUserId == null ||
            _currentUserId!.isEmpty ||
            entry.key != _currentUserId)
          TypingParticipant(
            userId: entry.key,
            displayName: entry.value.displayName,
          ),
    ]);
  }

  void notifyTyping(String outingId, String text) {
    if (_disposed || !_activeOutings.containsKey(outingId)) return;
    _typing.notifyTextChanged(outingId, text);
  }

  void stopTyping(String outingId) {
    if (_disposed) return;
    _typing.stopLocalTyping(outingId);
  }

  void notifyRecording(String outingId, bool isRecording) {
    if (_disposed || !_activeOutings.containsKey(outingId)) return;
    final override = _emitRecordingOverride;
    if (override != null) {
      override(outingId, isRecording);
    } else {
      _socket?.emitRecording(outingId: outingId, isRecording: isRecording);
    }
  }

  /// Opens REST history and joins the outing Socket.IO room for live delivery.
  Future<void> subscribe(
    String outingId, {
    String? userId,
    bool forceRefresh = false,
  }) async {
    if (userId != null && userId.isNotEmpty) {
      _currentUserId = userId;
    }
    if (_disposed) return;
    final socket = _socket;
    if (socket != null) {
      _messageSub ??= socket.messages.listen(_onSocketMessage);
      _typingSub ??= socket.typingEvents.listen(_onSocketTyping);
      _recordingSub ??= socket.recordingEvents.listen(_onSocketRecording);
      _connectionSub ??= socket.connectionChanges.listen((connected) {
        if (!connected) {
          _typing.clearAll(emitStop: false);
          _clearAllRecording();
        }
        notifyListeners();
      });
    }
    final subscriptions = _activeOutings.update(
      outingId,
      (n) => n + 1,
      ifAbsent: () => 1,
    );
    if (subscriptions == 1) unawaited(_socket?.joinOuting(outingId));
    await load(
      outingId,
      forceRefresh: forceRefresh || subscriptions == 1,
      userId: _currentUserId,
    );
  }

  Future<void> unsubscribe(String outingId) async {
    final subscriptions = _activeOutings[outingId] ?? 0;
    if (subscriptions > 1) {
      _activeOutings[outingId] = subscriptions - 1;
      return;
    }
    if (subscriptions == 0) return;
    _activeOutings.remove(outingId);
    _typing.clearOuting(outingId, emitStop: true);
    _clearRecordingForOuting(outingId);
    if (_activeOutings.isEmpty) {
      unawaited(_messageSub?.cancel());
      unawaited(_typingSub?.cancel());
      unawaited(_recordingSub?.cancel());
      unawaited(_connectionSub?.cancel());
      _messageSub = null;
      _typingSub = null;
      _recordingSub = null;
      _connectionSub = null;
    }
    await _socket?.leaveOuting(outingId);
  }

  bool hasOlder(String outingId) => repository.hasOlderMessages(outingId);
  bool isLoadingOlder(String outingId) => _loadingOlder.contains(outingId);

  Future<void> loadOlder(String outingId) async {
    if (!hasOlder(outingId) || !_loadingOlder.add(outingId)) return;
    final generation = _generation;
    notifyListeners();
    final result = await repository.getOlderMessages(outingId);
    if (generation != _generation) return;
    _loadingOlder.remove(outingId);
    result.fold((failure) {
      AppErrorFeedback.report(
        failure,
        kind: AppErrorKind.load,
        context: 'loadOlderOutingChat',
      );
    }, (items) => _mergeMessages(outingId, items));
    notifyListeners();
  }

  void _mergeMessages(String outingId, List<ChatMessage> items) {
    var merged = messagesFor(outingId);
    for (final item in _withMine(items, _currentUserId)) {
      merged = upsertOutingChatMessage(merged, item);
    }
    _messages[outingId] = merged;
  }

  Future<void> load(
    String outingId, {
    bool forceRefresh = false,
    String? userId,
  }) async {
    if (userId != null && userId.isNotEmpty) {
      _currentUserId = userId;
    }

    if (isLoading(outingId)) {
      if (forceRefresh) _pendingForceRefresh.add(outingId);
      return;
    }
    final generation = _generation;
    final cached = repository.cachedMessages(outingId);
    if (cached.isNotEmpty) {
      _mergeMessages(outingId, cached);
      notifyListeners();
    }

    _loading[outingId] = true;
    _liveDuringLoad[outingId] = [];
    _errorMessage = null;
    notifyListeners();

    final result = await repository.getMessages(
      outingId,
      forceRefresh: forceRefresh,
    );
    if (generation != _generation) return;
    result.fold(
      (failure) {
        if (failure.statusCode == 401 ||
            failure.statusCode == 403 ||
            failure.statusCode == 404) {
          _messages.remove(outingId);
        }
        _errorMessage = AppErrorFeedback.messageOf(failure);
        if (messagesFor(outingId).isEmpty) {
          AppErrorFeedback.report(
            failure,
            kind: AppErrorKind.load,
            context: 'loadOutingChat',
          );
        }
      },
      (items) {
        if (forceRefresh) {
          _messages[outingId] = _withMine(items, _currentUserId);
        } else {
          _mergeMessages(outingId, items);
        }
        _mergeMessages(outingId, _liveDuringLoad[outingId] ?? []);
        _errorMessage = null;
      },
    );
    _loading[outingId] = false;
    _liveDuringLoad.remove(outingId);
    _loaded[outingId] = true;
    notifyListeners();
    if (_pendingForceRefresh.remove(outingId) &&
        !_disposed &&
        generation == _generation) {
      await load(outingId, forceRefresh: true, userId: _currentUserId);
    }
  }

  Future<bool> sendMessage({
    required String outingId,
    required String text,
    required String senderId,
    required String senderName,
    String? avatar,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || isSending(outingId)) return false;

    final generation = _generation;
    _currentUserId = senderId;
    _sending[outingId] = true;
    notifyListeners();

    final result = await repository.sendMessage(
      outingId: outingId,
      text: trimmed,
      senderId: senderId,
      senderName: senderName,
      avatar: avatar,
    );

    if (generation != _generation) return false;
    var ok = false;
    result.fold(
      (failure) {
        _errorMessage = AppErrorFeedback.messageOf(failure);
        AppErrorFeedback.report(
          failure,
          kind: AppErrorKind.send,
          context: 'sendOutingChat',
        );
      },
      (message) {
        // REST response is canonical; socket echo dedupes by id in upsert.
        _messages[outingId] = upsertOutingChatMessage(
          messagesFor(outingId),
          message.copyWith(isMine: true),
        );
        _errorMessage = null;
        ok = true;
        if (message.deliveryStatus == MessageDeliveryStatus.pending) {
          onQueued?.call();
        }
      },
    );
    _sending[outingId] = false;
    notifyListeners();
    return ok;
  }

  Future<bool> sendVoiceMessage({
    required String outingId,
    required String filePath,
    required int durationMs,
    required List<int> waveform,
    required String senderId,
    required String senderName,
    String? avatar,
    String? existingClientMessageId,
    String? existingMediaReference,
    Future<UploadedMedia> Function({
      required String path,
      required String outingId,
      void Function(MediaUploadProgress progress)? onProgress,
    })?
    uploadOverride,
  }) async {
    notifyRecording(outingId, false);
    final uploader =
        uploadOverride ??
        (_mediaUploads == null
            ? null
            : ({
                required String path,
                required String outingId,
                void Function(MediaUploadProgress progress)? onProgress,
              }) => _mediaUploads.uploadLocalAudio(
                path: path,
                outingId: outingId,
                onProgress: onProgress,
              ));
    final existingMediaId = parseMediaId(existingMediaReference);
    if (existingMediaId == null && uploader == null) return false;

    final generation = _generation;
    _currentUserId = senderId;
    final clientMessageId = existingClientMessageId ?? newClientUuid();
    final now = DateTime.now();
    final localId = 'local_$clientMessageId';
    final pending = ChatMessage(
      id: localId,
      clientMessageId: clientMessageId,
      outingId: outingId,
      sender: senderName,
      text: '',
      time: '${now.hour}:${now.minute.toString().padLeft(2, '0')}',
      isMine: true,
      avatar: avatar,
      senderId: senderId,
      sentAt: now,
      deliveryStatus: MessageDeliveryStatus.pending,
      messageType: ChatMessageType.voice,
      audioUrl: existingMediaReference,
      audioDurationMs: durationMs,
      audioWaveform: List.unmodifiable(waveform),
      localAudioPath: filePath,
    );
    _messages[outingId] = upsertOutingChatMessage(
      messagesFor(outingId),
      pending,
    );
    unawaited(repository.enqueueVoiceMessage(pending));
    notifyListeners();

    String? uploadedMediaId = existingMediaId;
    String? uploadedReference = existingMediaReference;
    try {
      if (uploadedMediaId == null) {
        _voiceUploadProgress[clientMessageId] = (
          stage: MediaUploadStage.uploading,
          fraction: 0,
        );
        notifyListeners();
        final uploaded = await uploader!(
          path: filePath,
          outingId: outingId,
          onProgress: (progress) {
            if (_disposed || generation != _generation) return;
            _voiceUploadProgress[clientMessageId] = progress;
            notifyListeners();
          },
        );
        if (generation != _generation) return false;
        uploadedMediaId = uploaded.mediaId;
        uploadedReference = uploaded.reference;
        final withMedia = pending.copyWith(audioUrl: uploadedReference);
        _messages[outingId] = upsertOutingChatMessage(
          messagesFor(outingId),
          withMedia,
        );
        await repository.updateQueuedVoiceMessage(withMedia);
        notifyListeners();
      }

      ChatMessage? saved;
      final socket = _socket;
      if (socket != null && socket.isRoomConnected(outingId)) {
        saved = await socket.sendVoiceMessage(
          outingId: outingId,
          audioMediaId: uploadedMediaId,
          audioDurationMs: durationMs,
          audioWaveform: waveform,
          clientMessageId: clientMessageId,
        );
      }

      if (saved == null) {
        final result = await repository.sendVoiceMessage(
          outingId: outingId,
          audioMediaId: uploadedMediaId,
          audioDurationMs: durationMs,
          audioWaveform: waveform,
          senderId: senderId,
          senderName: senderName,
          clientMessageId: clientMessageId,
          avatar: avatar,
        );
        if (generation != _generation) return false;
        result.fold((failure) {
          _errorMessage = AppErrorFeedback.messageOf(failure);
          AppErrorFeedback.report(
            failure,
            kind: AppErrorKind.send,
            context: 'sendOutingChatVoice',
          );
        }, (remote) => saved = remote);
      }

      if (generation != _generation) return false;
      final canonical = saved;
      if (canonical != null) {
        unawaited(repository.removeQueuedVoiceMessage(clientMessageId));
        final enriched = canonical.copyWith(
          isMine: true,
          localAudioPath: filePath,
          deliveryStatus: MessageDeliveryStatus.sent,
        );
        _messages[outingId] = upsertOutingChatMessage(
          messagesFor(outingId),
          enriched,
        );
        unawaited(persistLiveMessage?.call(enriched));
        _errorMessage = null;
        return true;
      }
      final failed = pending.copyWith(
        audioUrl: uploadedReference,
        deliveryStatus: MessageDeliveryStatus.failed,
      );
      unawaited(repository.updateQueuedVoiceMessage(failed));
      _messages[outingId] = [
        for (final m in messagesFor(outingId))
          if (m.id == localId) failed else m,
      ];
      return false;
    } on MediaUploadException catch (error) {
      if (generation != _generation) return false;
      final failure = NetworkFailure(error.message);
      _errorMessage = error.message;
      AppErrorFeedback.report(
        failure,
        kind: AppErrorKind.send,
        context: 'uploadOutingChatVoice',
      );
      final failed = pending.copyWith(
        audioUrl: uploadedReference,
        deliveryStatus: MessageDeliveryStatus.failed,
      );
      unawaited(repository.updateQueuedVoiceMessage(failed));
      _messages[outingId] = [
        for (final m in messagesFor(outingId))
          if (m.id == localId) failed else m,
      ];
      return false;
    } catch (_) {
      if (generation != _generation) return false;
      final failed = pending.copyWith(
        audioUrl: uploadedReference,
        deliveryStatus: MessageDeliveryStatus.failed,
      );
      unawaited(repository.updateQueuedVoiceMessage(failed));
      _messages[outingId] = [
        for (final m in messagesFor(outingId))
          if (m.id == localId) failed else m,
      ];
      return false;
    } finally {
      _voiceUploadProgress.remove(clientMessageId);
      if (generation == _generation) {
        notifyListeners();
      }
    }
  }

  Future<bool> mutateMessage(
    String outingId,
    String messageId, {
    String? text,
  }) async {
    if (isSending(outingId)) return false;
    _sending[outingId] = true;
    notifyListeners();
    final generation = _generation;
    final result = await repository.mutateMessage(
      outingId,
      messageId,
      text: text,
    );
    if (generation != _generation) return false;
    _sending[outingId] = false;
    notifyListeners();
    return result.fold(
      (failure) {
        AppErrorFeedback.report(
          failure,
          kind: AppErrorKind.send,
          context: 'mutateOutingChat',
        );
        return false;
      },
      (message) {
        _applyLiveMessage(message);
        return true;
      },
    );
  }

  Future<void> retryMessage(ChatMessage message) async {
    final generation = _generation;
    if (message.isVoice &&
        onQueued == null &&
        message.outingId != null &&
        message.senderId != null &&
        message.clientMessageId != null) {
      await sendVoiceMessage(
        outingId: message.outingId!,
        filePath: message.localAudioPath ?? '',
        durationMs: message.audioDurationMs ?? 500,
        waveform: message.audioWaveform,
        senderId: message.senderId!,
        senderName: message.sender,
        avatar: message.avatar,
        existingClientMessageId: message.clientMessageId,
        existingMediaReference: message.audioUrl,
      );
      return;
    }
    final result = await repository.retryMessage(message);
    if (generation != _generation) return;
    result.fold(
      (failure) => AppErrorFeedback.report(failure, kind: AppErrorKind.send),
      (pending) {
        _applyLiveMessage(pending);
        onQueued?.call();
      },
    );
  }

  Future<void> markRead(String outingId) async {
    final generation = _generation;
    final result = await repository.markRead(outingId);
    if (generation != _generation) return;
    result.fold((_) {}, (read) {
      _unread[outingId] = read.unreadCount;
      _unreadChatCount = read.unreadChatCount;
      notifyListeners();
    });
  }

  void clear() {
    _generation++;
    unawaited(_messageSub?.cancel());
    unawaited(_typingSub?.cancel());
    unawaited(_recordingSub?.cancel());
    unawaited(_connectionSub?.cancel());
    _messageSub = null;
    _typingSub = null;
    _recordingSub = null;
    _connectionSub = null;
    _typing.clearAll(emitStop: false);
    _clearAllRecording();
    _loadingOlder.clear();
    _pendingForceRefresh.clear();
    _liveDuringLoad.clear();
    _voiceUploadProgress.clear();
    _activeOutings.clear();
    _messages = {};
    _loading = {};
    _loaded = {};
    _sending = {};
    _unread = {};
    _unreadChatCount = 0;
    _errorMessage = null;
    _currentUserId = null;
    repository.clearCache();
    unawaited(_socket?.disconnect());
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _activeOutings.clear();
    _messageSub?.cancel();
    _typingSub?.cancel();
    _recordingSub?.cancel();
    _connectionSub?.cancel();
    _sendSub?.cancel();
    _typing.dispose();
    _clearAllRecording();
    unawaited(_socket?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  void _onSocketTyping(OutingChatTypingSocketEvent event) {
    if (_disposed || !_activeOutings.containsKey(event.outingId)) return;
    _typing.handleRemoteEvent(event, currentUserId: _currentUserId);
  }

  void _onSocketRecording(OutingChatRecordingSocketEvent event) {
    if (_disposed || !_activeOutings.containsKey(event.outingId)) return;
    if (_currentUserId != null &&
        _currentUserId!.isNotEmpty &&
        event.userId == _currentUserId) {
      return;
    }
    if (!event.isRecording) {
      _clearRecordingUser(event.outingId, event.userId);
      return;
    }
    final outingMap = _recordingRemote.putIfAbsent(event.outingId, () => {});
    outingMap[event.userId]?.timer.cancel();
    final timer = Timer(const Duration(seconds: 6), () {
      if (_disposed) return;
      _clearRecordingUser(event.outingId, event.userId);
    });
    outingMap[event.userId] = (
      displayName: event.displayName.trim(),
      timer: timer,
    );
    notifyListeners();
  }

  void _clearRecordingUser(String outingId, String userId) {
    final map = _recordingRemote[outingId];
    final removed = map?.remove(userId);
    if (removed == null) return;
    removed.timer.cancel();
    if (map!.isEmpty) _recordingRemote.remove(outingId);
    notifyListeners();
  }

  void _clearRecordingForOuting(String outingId) {
    final map = _recordingRemote.remove(outingId);
    if (map == null) return;
    for (final entry in map.values) {
      entry.timer.cancel();
    }
  }

  void _clearAllRecording() {
    for (final map in _recordingRemote.values) {
      for (final entry in map.values) {
        entry.timer.cancel();
      }
    }
    _recordingRemote.clear();
  }

  void _onSocketMessage(ChatMessage message) {
    final outingId = message.outingId;
    if (outingId == null || outingId.isEmpty) return;
    if (!_activeOutings.containsKey(outingId) &&
        !(_socket?.joinedOutingIds.contains(outingId) ?? false)) {
      return;
    }
    if (message.senderId != null && message.senderId!.isNotEmpty) {
      _typing.clearRemoteUser(outingId, message.senderId!);
      _clearRecordingUser(outingId, message.senderId!);
    }

    unawaited(persistLiveMessage?.call(message));
    _applyLiveMessage(message);
  }

  void _applyLiveMessage(ChatMessage message) {
    final outingId = message.outingId;
    if (outingId == null || !_activeOutings.containsKey(outingId)) return;
    _liveDuringLoad[outingId]?.add(message);
    final enriched = message.copyWith(
      isMine:
          (_currentUserId != null && message.senderId == _currentUserId) ||
          message.isMine,
    );
    final current = messagesFor(outingId);
    if (current.any(
      (item) =>
          item.id == enriched.id &&
          item.deliveryStatus == enriched.deliveryStatus &&
          item.text == enriched.text &&
          item.sender == enriched.sender &&
          item.audioUrl == enriched.audioUrl &&
          item.audioDurationMs == enriched.audioDurationMs &&
          item.isDeleted == enriched.isDeleted &&
          item.localAudioPath == enriched.localAudioPath,
    )) {
      return;
    }
    _messages[outingId] = upsertOutingChatMessage(current, enriched);
    notifyListeners();
  }

  Future<void> recoverActiveChats() async {
    if (_activeOutings.isEmpty) return;
    if (_socket != null) await _socket.recover();
    for (final outingId in _activeOutings.keys.toList()) {
      await load(outingId, forceRefresh: true, userId: _currentUserId);
    }
  }

  List<ChatMessage> _withMine(List<ChatMessage> items, String? userId) {
    if (userId == null || userId.isEmpty) return List.of(items);
    return [
      for (final item in items)
        item.copyWith(isMine: item.senderId == userId || item.isMine),
    ];
  }
}
