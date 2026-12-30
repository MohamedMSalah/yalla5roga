import 'package:yalla_5roga/core/security/app_attestation.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/network/realtime_change.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:yalla_5roga/core/error/error_blueprint_logger.dart';
import 'package:yalla_5roga/core/error/error_codes.dart';
import 'package:yalla_5roga/core/error/error_context.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/features/chat/data/models/chat_message_model.dart';
import 'package:yalla_5roga/features/chat/domain/entities/chat_message.dart';
import 'package:yalla_5roga/features/smart_meetup/domain/entities/smart_meetup_realtime_event.dart';

typedef OutingChatTokenProvider = Future<String?> Function({bool forceRefresh});
typedef NotificationSocketEvent = ({int session, Map<String, dynamic>? data});

/// Shared session Socket.IO client for chat and domain changes.
///
/// Messages are written via REST. Chat, arrivals and the app coordinator share
/// this transport; authorized rooms do not create additional connections.
///
/// [baseUrl] must match Dio `API_BASE_URL`. Production builds already require
/// `https` there, which yields a `wss` Socket.IO transport.
class OutingChatSocketClient {
  OutingChatSocketClient({required this.baseUrl, required this.tokenProvider});

  final String baseUrl;
  final OutingChatTokenProvider tokenProvider;

  io.Socket? _socket;
  final _owners = <Object>{};
  bool _foreground = true;
  Timer? _authRetry;

  bool get hasDemand => _owners.isNotEmpty || _desiredOutingIds.isNotEmpty;
  bool get _canConnect =>
      !_disposed && _foreground && _networkAvailable && hasDemand;

  void retain(Object owner) {
    if (_disposed) return;
    _owners.add(owner);
    unawaited(ensureConnected());
  }

  void release(Object owner) {
    _owners.remove(owner);
    if (!hasDemand) _suspend();
  }

  /// Suspend the transport without discarding active viewers or replay cursor.
  void setForeground(bool foreground) {
    _foreground = foreground;
    if (!foreground) _suspend();
  }

  void _suspend() {
    _session++;
    _reconciling = null;
    _connecting = false;
    _authRetry?.cancel();
    _authRetry = null;
    _authRetryScheduled = false;
    _authAttempts = 0;
    _forceTokenRefresh = false;
    for (final timer in _joinRetries.values) {
      timer.cancel();
    }
    _joinRetries.clear();
    _joinAttempts.clear();
    _joined.clear();
    _joining.clear();
    _joinedGroups.clear();
    _joiningGroups.clear();
    _groupJoins.clear();
    _outingJoins.clear();
    unawaited(_disposeSocket());
    _emitConnection(false);
  }

  final _desiredOutingIds = <String>{};
  final _desiredGroupIds = <String>{};
  final _joinedGroups = <String>{};
  final _groupJoins = <String, Object>{};
  final _outingJoins = <String, Object>{};
  final _joiningGroups = <String, Future<void>>{};
  final _messageController = StreamController<ChatMessage>.broadcast();
  final _readController =
      StreamController<OutingChatReadSocketEvent>.broadcast();
  final _typingController =
      StreamController<OutingChatTypingSocketEvent>.broadcast();
  final _recordingController =
      StreamController<OutingChatRecordingSocketEvent>.broadcast();
  final _messageStatusController =
      StreamController<OutingChatMessageStatusSocketEvent>.broadcast();
  final _arrivalController = StreamController<String>.broadcast();
  final _dataController = StreamController<RealtimeChange>.broadcast();
  final _notificationController =
      StreamController<NotificationSocketEvent>.broadcast();
  final _meetupController =
      StreamController<SmartMeetupRealtimeEvent>.broadcast();
  Stream<RealtimeChange> get dataChanges => _dataController.stream;
  Stream<NotificationSocketEvent> get notificationChanges =>
      _notificationController.stream;
  Stream<SmartMeetupRealtimeEvent> get meetupChanges =>
      _meetupController.stream;

  int _session = 0;
  int get sessionGeneration => _session;
  final _dataCursor = RealtimeCursor();
  Future<bool>? _reconciling;
  final _joined = <String>{};
  final _rejectedRooms = <String>{};
  final _joinRetries = <String, Timer>{};
  final _joinAttempts = <String, int>{};
  static const _maxJoinRetries = 5;
  final _joining = <String, Future<void>>{};
  final _connectionController = StreamController<bool>.broadcast();
  Completer<void>? _connectCompleter;
  var _connecting = false;
  var _disposed = false;
  var _authRetryScheduled = false;
  var _forceTokenRefresh = false;
  int _authAttempts = 0;

  Stream<ChatMessage> get messages => _messageController.stream;
  Stream<OutingChatReadSocketEvent> get reads => _readController.stream;
  Stream<OutingChatTypingSocketEvent> get typingEvents =>
      _typingController.stream;
  Stream<OutingChatRecordingSocketEvent> get recordingEvents =>
      _recordingController.stream;
  Stream<OutingChatMessageStatusSocketEvent> get messageStatusUpdates =>
      _messageStatusController.stream;
  Stream<String> get arrivalChanges => _arrivalController.stream;
  Stream<bool> get connectionChanges => _connectionController.stream;

  bool get isConnected => _socket?.connected ?? false;
  bool _unavailable = false;
  bool _networkAvailable = true;
  bool get isReconnecting =>
      _canConnect && !_unavailable && (_connecting || _socket != null);
  bool isRoomConnected(String id) =>
      _networkAvailable && isConnected && _joined.contains(id);
  bool isRoomReconnecting(String id) =>
      _networkAvailable &&
      isReconnecting &&
      !_rejectedRooms.contains(id) &&
      (_joinAttempts[id] ?? 0) < _maxJoinRetries;

  void setNetworkAvailable(bool online) {
    _networkAvailable = online;
    if (!online) _suspend();
    _emitConnection(isConnected);
  }

  /// Rooms the app intends to occupy (survive transient join failures).
  Set<String> get joinedOutingIds => Set.unmodifiable(_desiredOutingIds);

  Future<void> ensureConnected() async {
    if (!_canConnect) return;
    if (_socket?.connected == true) return;
    if (_connecting) {
      await (_connectCompleter?.future ?? Future<void>.value());
      return;
    }

    // Prefer Socket.IO reconnection on an existing manager over a second socket.
    final existing = _socket;
    if (existing != null) {
      if (!existing.connected) {
        existing.connect();
        await (_connectCompleter?.future ??
            Future<void>.delayed(const Duration(milliseconds: 50)));
      }
      return;
    }

    final session = _session;
    _unavailable = false;
    _connecting = true;
    _emitConnection(false);
    _connectCompleter = Completer<void>();
    try {
      final token = await tokenProvider(forceRefresh: _forceTokenRefresh);
      _forceTokenRefresh = false;
      if (session != _session || !_canConnect) return;
      if (token == null || token.isEmpty) {
        _scheduleAuthRetryIfNeeded('unauthorized');
        return;
      }

      final socket = io.io(
        baseUrl,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .enableForceNew()
            .enableReconnection()
            .setReconnectionAttempts(5)
            .setReconnectionDelay(1000)
            .setReconnectionDelayMax(8000)
            // Auth callback runs on every (re)connect â€” never trust client userId.
            .setAuthFn((callback) {
              tokenProvider()
                  .then((fresh) async {
                    final proof = await AppAttestation.proof();
                    if (_disposed || session != _session) return;
                    callback({'token': fresh ?? token, 'appCheck': ?proof});
                  })
                  .catchError((Object error) {
                    if (_disposed || session != _session) return;
                    if (kDebugMode) {
                      debugPrint('[OutingChatSocket] auth unavailable');
                    }
                    callback({'token': token});
                  });
            })
            .build(),
      );

      socket.onConnect((_) {
        if (_disposed || session != _session) return;
        _unavailable = false;
        debugPrint('[OutingChatSocket] connected');
        _authRetryScheduled = false;
        _authRetry?.cancel();
        _authRetry = null;
        _authAttempts = 0;
        _emitConnection(true);
        if (!(_connectCompleter?.isCompleted ?? true)) {
          _connectCompleter?.complete();
        }
        unawaited(_rejoinAll());
      });
      socket.onDisconnect((_) {
        if (_disposed || session != _session) return;
        _joinedGroups.clear();
        _joiningGroups.clear();
        _joined.clear();
        _joining.clear();
        debugPrint('[OutingChatSocket] disconnected');
        _emitConnection(false);
      });
      socket.io.on('reconnect_failed', (_) {
        if (_disposed || session != _session) return;
        _unavailable = true;
        _emitConnection(false);
      });
      socket.io.on('reconnect_attempt', (_) {
        if (_disposed || session != _session) return;
        _unavailable = false;
        _emitConnection(false);
      });
      socket.onConnectError((error) {
        if (_disposed || session != _session) return;
        _unavailable = true;
        ErrorBlueprintLogger.log(
          error: ServerException(error.toString(), ErrorCodes.socket),
          context: const ErrorContext(
            feature: 'Chat',
            layer: 'Socket',
            operation: 'Connect',
            endpoint: '/socket.io',
          ),
          possibleCause: 'Socket.IO connect failed â€” auth token, network, or server down',
        );
        _emitConnection(false);
        if (!(_connectCompleter?.isCompleted ?? true)) {
          _connectCompleter?.complete();
        }
        _scheduleAuthRetryIfNeeded(error);
      });
      socket.on('catalog:changed', (_) {
        if (!_disposed && session == _session) {
          _dataController.add(
            RealtimeChange(kind: 'catalog', session: session),
          );
        }
      });
      socket.on('data:changed', (dynamic raw) {
        final data = _asStringKeyedMap(raw);
        final kind = data?['kind'];
        final id = data?['id'];
        if (!_disposed &&
            session == _session &&
            kind is String &&
            _dataCursor.accept(_asStringKeyedMap(data?['cursor']))) {
          _dataController.add(
            RealtimeChange(
              kind: kind,
              id: id is String ? id : null,
              payload: _asStringKeyedMap(data?['payload']),
              session: session,
            ),
          );
        }
      });
      // Treat voting messages as invalidations, never as a private ballot.
      // AppSync coalesces these with data:changed by outing ID.
      for (final topic in const [
        'outing:voting_round_updated',
        'outing:voting_tie_detected',
        'outing:voting_revote_started',
        'outing:location_confirmed',
      ]) {
        socket.on(topic, (raw) {
          if (_disposed || session != _session || _socket != socket) return;
          final id = _asStringKeyedMap(raw)?['outingId'];
          if (id is! String || id.isEmpty || id.contains('/')) return;
          _dataController.add(
            RealtimeChange(kind: 'outing', id: id, session: session),
          );
        });
      }
      for (final change in SmartMeetupChange.values) {
        if (change == SmartMeetupChange.discovery) continue;
        socket.on(change.topic, (raw) {
          if (_disposed || session != _session || _socket != socket) return;
          final payload = _asStringKeyedMap(raw);
          if (payload == null) return;
          final event = SmartMeetupRealtimeEvent.fromMessage(change, payload);
          if (event != null) _meetupController.add(event);
        });
      }
      for (final stage in SmartMeetupRealtimeEvent.discoveryStages) {
        socket.on('smart_meetup:$stage', (raw) {
          if (_disposed || session != _session || _socket != socket) return;
          final payload = _asStringKeyedMap(raw);
          if (payload == null) return;
          final event = SmartMeetupRealtimeEvent.fromDiscovery(stage, payload);
          if (event != null) _meetupController.add(event);
        });
      }
      for (final topic in [
        'notification:new',
        'notification:updated',
        'notification:deleted',
        'notification:sync',
      ]) {
        socket.on(topic, (raw) {
          if (_disposed || session != _session || _socket != socket) return;
          if (topic == 'notification:sync') {
            _notificationController.add((session: session, data: null));
          } else if (raw is Map<String, dynamic>) {
            _notificationController.add((session: session, data: raw));
          }
        });
      }
      socket.on('outing:message', (raw) {
        if (session == _session) _onMessage(raw);
      });
      socket.on('outing:read', (raw) {
        if (session == _session) _onRead(raw);
      });
      socket.on('outing:typing', (raw) {
        if (session == _session) _onTyping(raw);
      });
      socket.on('outing:recording', (raw) {
        if (session == _session) _onRecording(raw);
      });
      socket.on('outing:message_status', (raw) {
        if (session == _session) _onMessageStatus(raw);
      });
      socket.on('outing:arrival_changed', (dynamic raw) {
        final id = _asStringKeyedMap(raw)?['outing_id'];
        if (!_disposed &&
            session == _session &&
            id is String &&
            id.isNotEmpty) {
          _arrivalController.add(id);
        }
      });

      _socket = socket;
      socket.connect();
      await _connectCompleter!.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );
    } catch (error) {
      if (session == _session) {
        _emitConnection(false);
        _scheduleAuthRetryIfNeeded('unauthorized');
      }
    } finally {
      if (session == _session) {
        _connecting = false;
        if (!(_connectCompleter?.isCompleted ?? true)) {
          _connectCompleter?.complete();
        }
      }
    }
  }

  Future<void> joinOuting(String outingId) async {
    if (_disposed || outingId.isEmpty) return;
    _desiredOutingIds.add(outingId);
    await ensureConnected();
    final socket = _socket;
    if (socket == null ||
        !socket.connected ||
        !_desiredOutingIds.contains(outingId) ||
        _joined.contains(outingId)) {
      return;
    }
    return _joining.putIfAbsent(outingId, () {
      final join = _join(socket, outingId);
      unawaited(
        join.whenComplete(() {
          if (identical(_joining[outingId], join)) _joining.remove(outingId);
        }),
      );
      return join;
    });
  }

  Future<Map<String, dynamic>?> joinMeetup(String sessionId) async {
    final socket = _socket;
    if (socket == null || !socket.connected) return null;
    final connection = socket.id;
    final ack = await _emitWithAck(socket, 'meetup:join', {
      'sessionId': sessionId,
    });
    return _socket == socket && socket.connected && socket.id == connection
        ? ack
        : null;
  }

  void leaveMeetup(String sessionId) {
    final socket = _socket;
    if (socket != null && socket.connected) {
      socket.emit('meetup:leave', {'sessionId': sessionId});
    }
  }

  Future<void> _join(io.Socket socket, String outingId) async {
    final intent = Object();
    _outingJoins[outingId] = intent;
    final connection = socket.id;
    final ack = await _emitWithAck(socket, 'outing:join', {
      'outingId': outingId,
    });
    if (_socket != socket ||
        socket.id != connection ||
        !identical(_outingJoins[outingId], intent)) {
      return;
    }
    if (ack['ok'] == true) {
      if (_desiredOutingIds.contains(outingId)) {
        _joined.add(outingId);
        _rejectedRooms.remove(outingId);
        _joinRetries.remove(outingId)?.cancel();
        _joinAttempts.remove(outingId);
        _emitConnection(true);
      } else {
        await leaveOuting(outingId);
      }
      return;
    }

    final error = ack['error']?.toString() ?? 'JOIN_FAILED';
    ErrorBlueprintLogger.log(
      error: ServerException(
        error,
        error == 'UNAUTHORIZED'
            ? ErrorCodes.unauthorized
            : error == 'FORBIDDEN'
            ? ErrorCodes.forbidden
            : ErrorCodes.socket,
      ),
      context: const ErrorContext(
        feature: 'Chat',
        layer: 'Socket',
        operation: 'Join outing room',
        endpoint: 'outing:join',
      ),
      possibleCause: 'Not a chat participant or socket auth rejected',
    );
    // Only drop intent on definitive authZ rejection â€” keep set for retries.
    if (error == 'FORBIDDEN' || error == 'UNAUTHORIZED') {
      _desiredOutingIds.remove(outingId);
      _rejectedRooms.add(outingId);
      if (!hasDemand) _suspend();
    } else if (_desiredOutingIds.contains(outingId)) {
      final attempt = _joinAttempts.update(
        outingId,
        (n) => n + 1,
        ifAbsent: () => 0,
      );
      _joinRetries.remove(outingId)?.cancel();
      // Keep room intent for resume/reconnect, but stop retrying in a loop.
      if (attempt >= _maxJoinRetries) {
        _emitConnection(isConnected);
        return;
      }
      _joinRetries[outingId] = Timer(
        Duration(seconds: 1 << attempt.clamp(0, 5)),
        () {
          _joinRetries.remove(outingId);
          if (!_disposed && _desiredOutingIds.contains(outingId)) {
            unawaited(joinOuting(outingId));
          }
        },
      );
    }
    _emitConnection(isConnected);
  }

  Future<void> leaveOuting(String outingId) async {
    _outingJoins.remove(outingId);
    _joining.remove(outingId);
    _joinRetries.remove(outingId)?.cancel();
    _joinAttempts.remove(outingId);
    _rejectedRooms.remove(outingId);
    _desiredOutingIds.remove(outingId);
    _joined.remove(outingId);
    final socket = _socket;
    if (socket != null && socket.connected) {
      socket.emit('outing:leave', {'outingId': outingId});
    }
    if (!hasDemand) _suspend();
  }

  /// Re-assert connection + rooms after foreground resume / network regain.
  Future<void> recover() async {
    if (_disposed) return;
    if (_unavailable) {
      _unavailable = false;
      if (_socket != null && !_socket!.connected) {
        await _disposeSocket();
      }
    }
    await ensureConnected();
    await _rejoinAll();
  }

  Future<void> disconnect() async {
    _owners.clear();
    _authRetry?.cancel();
    _authRetry = null;
    _session++;
    _dataCursor.clear();
    _reconciling = null;
    _connecting = false;
    _authRetryScheduled = false;
    _forceTokenRefresh = false;
    _authAttempts = 0;
    _desiredOutingIds.clear();
    _desiredGroupIds.clear();
    _joinedGroups.clear();
    _joiningGroups.clear();
    _groupJoins.clear();
    _outingJoins.clear();
    for (final timer in _joinRetries.values) {
      timer.cancel();
    }
    _joinRetries.clear();
    _joinAttempts.clear();
    _rejectedRooms.clear();
    _joined.clear();
    _joining.clear();
    await _disposeSocket();
    _emitConnection(false);
  }

  void emitTyping({required String outingId, required bool isTyping}) {
    if (_disposed || outingId.isEmpty) return;
    final socket = _socket;
    if (socket == null || !socket.connected || !_joined.contains(outingId)) {
      return;
    }
    socket.emit('outing:typing', {'outingId': outingId, 'isTyping': isTyping});
  }

  void emitRecording({required String outingId, required bool isRecording}) {
    if (_disposed || outingId.isEmpty) return;
    final socket = _socket;
    if (socket == null || !socket.connected || !_joined.contains(outingId)) {
      return;
    }
    socket.emit('outing:recording', {
      'outingId': outingId,
      'isRecording': isRecording,
    });
  }

  Future<SocketVoiceSendResult> sendVoiceMessage({
    required String outingId,
    required String audioMediaId,
    required int audioDurationMs,
    required List<int> audioWaveform,
    required String clientMessageId,
    String? replyToMessageId,
  }) async {
    if (_disposed || outingId.isEmpty || audioMediaId.isEmpty) {
      return const SocketVoiceSendResult(
        errorCode: 'INVALID_PAYLOAD',
        retryable: true,
      );
    }
    final socket = _socket;
    if (socket == null || !socket.connected || !_joined.contains(outingId)) {
      return const SocketVoiceSendResult(
        errorCode: 'NOT_IN_ROOM',
        retryable: true,
      );
    }
    final ack = await _emitWithAck(socket, 'outing:send_voice', {
      'outingId': outingId,
      'audioMediaId': audioMediaId,
      'audioDurationMs': audioDurationMs,
      'audioWaveform': audioWaveform,
      'clientMessageId': clientMessageId,
      if (replyToMessageId != null && replyToMessageId.isNotEmpty)
        'replyToMessageId': replyToMessageId,
    });
    if (ack['ok'] != true) {
      final code = ack['error']?.toString() ?? 'SEND_FAILED';
      final terminal =
          code == 'FORBIDDEN' ||
          code == 'CHAT_CLOSED' ||
          code == 'INVALID_MEDIA' ||
          code == 'NOT_FOUND';
      return SocketVoiceSendResult(errorCode: code, retryable: !terminal);
    }
    final raw = _asStringKeyedMap(ack['message']);
    if (raw == null) {
      return const SocketVoiceSendResult(
        errorCode: 'EMPTY_ACK',
        retryable: true,
      );
    }
    final message = ChatMessageModel.fromJson(raw, outingId: outingId);
    if (message.id.isEmpty) {
      return const SocketVoiceSendResult(
        errorCode: 'EMPTY_ACK',
        retryable: true,
      );
    }
    return SocketVoiceSendResult(message: message);
  }

  Future<List<ChatMessageStatusUpdate>?> acknowledgeMessagesDelivered(
    String outingId,
    List<String> messageIds,
  ) => _acknowledgeReceipt('outing:message_delivered', outingId, messageIds);

  Future<List<ChatMessageStatusUpdate>?> acknowledgeMessagesRead(
    String outingId,
    List<String> messageIds,
  ) => _acknowledgeReceipt('outing:message_read', outingId, messageIds);

  Future<List<ChatMessageStatusUpdate>?> _acknowledgeReceipt(
    String event,
    String outingId,
    List<String> messageIds,
  ) async {
    if (_disposed || outingId.isEmpty || messageIds.isEmpty) return null;
    final socket = _socket;
    if (socket == null || !socket.connected || !_joined.contains(outingId)) {
      return null;
    }
    final ack = await _emitWithAck(socket, event, {
      'outingId': outingId,
      'messageIds': messageIds,
    });
    if (ack['ok'] != true) return null;
    final rawUpdates = ack['updates'];
    if (rawUpdates is! List) return const [];
    final updates = <ChatMessageStatusUpdate>[];
    for (final item in rawUpdates) {
      final map = _asStringKeyedMap(item);
      if (map == null) continue;
      final parsed = ChatMessageStatusUpdate.tryFromJson(map);
      if (parsed != null) updates.add(parsed);
    }
    return updates;
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _messageController.close();
    await _readController.close();
    await _typingController.close();
    await _recordingController.close();
    await _messageStatusController.close();
    await _connectionController.close();
    await _arrivalController.close();
    await _dataController.close();
    await _notificationController.close();
    await _meetupController.close();
  }

  Future<void> _rejoinAll() async {
    await Future.wait(_desiredOutingIds.toList().map(joinOuting));
    await syncGroups(_desiredGroupIds.toList());
  }

  /// Synchronizes authorized group subscriptions on the same session socket.
  Future<void> syncGroups(Iterable<String> ids) async {
    final desired = ids.toSet();
    final removed = _desiredGroupIds.difference(desired);
    _desiredGroupIds
      ..clear()
      ..addAll(desired);
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    for (final id in removed) {
      _groupJoins.remove(id);
      _joiningGroups.remove(id);
      _joinedGroups.remove(id);
      socket.emit('group:leave', {'groupId': id});
    }
    await Future.wait(
      desired.map(
        (id) => _joiningGroups.putIfAbsent(id, () {
          final join = _joinGroup(socket, id);
          unawaited(
            join.whenComplete(() {
              if (identical(_joiningGroups[id], join)) {
                _joiningGroups.remove(id);
              }
            }),
          );
          return join;
        }),
      ),
    );
  }

  Future<void> _joinGroup(io.Socket socket, String id) async {
    if (_joinedGroups.contains(id)) return;
    final intent = Object();
    _groupJoins[id] = intent;
    final connection = socket.id;
    final ack = await _emitWithAck(socket, 'group:join', {'groupId': id});
    if (_socket != socket ||
        socket.id != connection ||
        !identical(_groupJoins[id], intent)) {
      return;
    }
    if (ack['ok'] == true && _desiredGroupIds.contains(id)) {
      _joinedGroups.add(id);
    }
  }

  /// Replay only missed invalidations. False requests a bounded stale-cache fallback.
  Future<bool> reconcileData() {
    final session = _session;
    return _reconciling ??= _reconcileData().whenComplete(() {
      if (session == _session) _reconciling = null;
    });
  }

  Future<bool> _reconcileData() async {
    final socket = _socket;
    final session = _session;
    if (socket == null || !socket.connected) return false;
    final result = await _emitWithAck(
      socket,
      'data:reconcile',
      _dataCursor.checkpoint ?? {},
    );
    if (_disposed || session != _session || result['ok'] != true) return false;
    _dataCursor.acknowledge(_asStringKeyedMap(result['cursor']));
    final changes = result['changes'];
    if (changes is List) {
      for (final raw in changes) {
        final change = _asStringKeyedMap(raw);
        final kind = change?['kind'];
        if (kind is String &&
            _dataCursor.accept(_asStringKeyedMap(change?['cursor']))) {
          _dataController.add(
            RealtimeChange(
              kind: kind,
              id: change?['id'] as String?,
              session: session,
            ),
          );
        }
      }
    }
    return result['reset'] == false;
  }

  void _scheduleAuthRetryIfNeeded(dynamic error) {
    if (!_canConnect || _authRetryScheduled || _authAttempts >= 5) return;
    final text = error.toString().toLowerCase();
    final unauthorized =
        text.contains('unauthorized') ||
        text.contains('auth') && text.contains('fail');
    if (!unauthorized) return;

    _authRetryScheduled = true;
    final session = _session;
    final seconds = 1 << _authAttempts.clamp(0, 6);
    _authAttempts++;
    _authRetry = Timer(Duration(seconds: seconds), () async {
      if (!_canConnect || session != _session) return;
      await _disposeSocket();
      if (_disposed || session != _session) return;
      _authRetryScheduled = false;
      _forceTokenRefresh = true;
      await ensureConnected();
    });
  }

  void _onMessage(dynamic raw) {
    if (_disposed || _messageController.isClosed) return;
    final map = _asStringKeyedMap(raw);
    if (map == null) return;
    final message = ChatMessageModel.fromJson(map);
    if (message.id.isEmpty) return;
    _messageController.add(message);
  }

  void _onRead(dynamic raw) {
    if (_disposed || _readController.isClosed) return;
    final map = _asStringKeyedMap(raw);
    if (map == null) return;
    final outingId = (map['outing_id'] ?? map['outingId'])?.toString() ?? '';
    final userId = (map['user_id'] ?? map['userId'])?.toString() ?? '';
    if (outingId.isEmpty || userId.isEmpty) return;
    final lastReadRaw = map['last_read_at'] ?? map['lastReadAt'];
    _readController.add(
      OutingChatReadSocketEvent(
        outingId: outingId,
        userId: userId,
        lastReadAt: DateTime.tryParse(lastReadRaw?.toString() ?? ''),
      ),
    );
  }

  void _onTyping(dynamic raw) {
    if (_disposed || _typingController.isClosed) return;
    final map = _asStringKeyedMap(raw);
    if (map == null) return;
    final outingId = (map['outing_id'] ?? map['outingId'])?.toString() ?? '';
    final userId = (map['user_id'] ?? map['userId'])?.toString() ?? '';
    if (outingId.isEmpty || userId.isEmpty) return;
    final displayName =
        (map['display_name'] ?? map['displayName'])?.toString() ?? '';
    final isTyping = map['is_typing'] == true || map['isTyping'] == true;
    final timestampRaw = map['timestamp'];
    _typingController.add(
      OutingChatTypingSocketEvent(
        outingId: outingId,
        userId: userId,
        displayName: displayName,
        isTyping: isTyping,
        timestamp: DateTime.tryParse(timestampRaw?.toString() ?? ''),
      ),
    );
  }

  void _onRecording(dynamic raw) {
    if (_disposed || _recordingController.isClosed) return;
    final map = _asStringKeyedMap(raw);
    if (map == null) return;
    final outingId = (map['outing_id'] ?? map['outingId'])?.toString() ?? '';
    final userId = (map['user_id'] ?? map['userId'])?.toString() ?? '';
    if (outingId.isEmpty || userId.isEmpty) return;
    final displayName =
        (map['display_name'] ?? map['displayName'])?.toString() ?? '';
    final isRecording =
        map['is_recording'] == true || map['isRecording'] == true;
    final timestampRaw = map['timestamp'];
    _recordingController.add(
      OutingChatRecordingSocketEvent(
        outingId: outingId,
        userId: userId,
        displayName: displayName,
        isRecording: isRecording,
        timestamp: DateTime.tryParse(timestampRaw?.toString() ?? ''),
      ),
    );
  }

  void _onMessageStatus(dynamic raw) {
    if (_disposed || _messageStatusController.isClosed) return;
    final map = _asStringKeyedMap(raw);
    if (map == null) return;
    final outingId = (map['outing_id'] ?? map['outingId'])?.toString() ?? '';
    final rawUpdates = map['updates'];
    if (outingId.isEmpty || rawUpdates is! List) return;
    final updates = <ChatMessageStatusUpdate>[];
    for (final item in rawUpdates) {
      final entry = _asStringKeyedMap(item);
      if (entry == null) continue;
      final parsed = ChatMessageStatusUpdate.tryFromJson(entry);
      if (parsed != null) updates.add(parsed);
    }
    if (updates.isEmpty) return;
    _messageStatusController.add(
      OutingChatMessageStatusSocketEvent(outingId: outingId, updates: updates),
    );
  }

  void _emitConnection(bool connected) {
    if (_disposed || _connectionController.isClosed) return;
    _connectionController.add(connected);
  }

  Future<Map<String, dynamic>> _emitWithAck(
    io.Socket socket,
    String event,
    Map<String, dynamic> payload,
  ) {
    if (!socket.connected) {
      return Future.value({'ok': false, 'error': 'DISCONNECTED'});
    }
    final completer = Completer<Map<String, dynamic>>();
    void onDisconnect(dynamic _) {
      if (!completer.isCompleted) {
        completer.complete({'ok': false, 'error': 'DISCONNECTED'});
      }
    }

    socket.once('disconnect', onDisconnect);
    socket.emitWithAck(
      event,
      payload,
      ack: (dynamic response) {
        final map = _asStringKeyedMap(response) ?? <String, dynamic>{};
        if (!completer.isCompleted) completer.complete(map);
      },
    );
    return completer.future
        .timeout(
          const Duration(seconds: 8),
          onTimeout: () => {'ok': false, 'error': 'ACK_TIMEOUT'},
        )
        .whenComplete(() {
          socket.off('disconnect', onDisconnect);
        });
  }

  Future<void> _disposeSocket() async {
    final socket = _socket;
    _socket = null;
    if (!(_connectCompleter?.isCompleted ?? true)) {
      _connectCompleter?.complete();
    }
    _connectCompleter = null;
    if (socket == null) return;
    try {
      socket.io.off('reconnect_failed');
      socket.io.off('reconnect_attempt');
      socket.clearListeners();
      socket.dispose();
    } catch (error) {
      if (kDebugMode) debugPrint('[OutingChatSocket] dispose error');
    }
  }

  Map<String, dynamic>? _asStringKeyedMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return {
        for (final entry in raw.entries) entry.key.toString(): entry.value,
      };
    }
    return null;
  }
}

class OutingChatReadSocketEvent {
  const OutingChatReadSocketEvent({
    required this.outingId,
    required this.userId,
    this.lastReadAt,
  });

  final String outingId;
  final String userId;
  final DateTime? lastReadAt;
}

class OutingChatTypingSocketEvent {
  const OutingChatTypingSocketEvent({
    required this.outingId,
    required this.userId,
    required this.displayName,
    required this.isTyping,
    this.timestamp,
  });

  final String outingId;
  final String userId;
  final String displayName;
  final bool isTyping;
  final DateTime? timestamp;
}

class OutingChatRecordingSocketEvent {
  const OutingChatRecordingSocketEvent({
    required this.outingId,
    required this.userId,
    required this.displayName,
    required this.isRecording,
    this.timestamp,
  });

  final String outingId;
  final String userId;
  final String displayName;
  final bool isRecording;
  final DateTime? timestamp;
}

class OutingChatMessageStatusSocketEvent {
  const OutingChatMessageStatusSocketEvent({
    required this.outingId,
    required this.updates,
  });

  final String outingId;
  final List<ChatMessageStatusUpdate> updates;
}

class SocketVoiceSendResult {
  const SocketVoiceSendResult({
    this.message,
    this.errorCode,
    this.retryable = false,
  });

  final ChatMessage? message;
  final String? errorCode;
  final bool retryable;
}
