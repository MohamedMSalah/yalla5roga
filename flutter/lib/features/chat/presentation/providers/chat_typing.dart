import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/chat/data/datasources/outing_chat_socket_client.dart';

class TypingParticipant {
  const TypingParticipant({required this.userId, required this.displayName});

  final String userId;
  final String displayName;
}

String? formatTypingIndicator(L10n l10n, List<String> displayNames) {
  final names = [
    for (final name in displayNames)
      if (name.trim().isNotEmpty) name.trim(),
  ];
  if (names.isEmpty) return null;
  if (names.length == 1) return l10n.chatTypingSingle(names[0]);
  if (names.length == 2) return l10n.chatTypingDouble(names[0], names[1]);
  return l10n.chatTypingSeveral;
}

String? formatRecordingIndicator(L10n l10n, List<String> displayNames) {
  final names = [
    for (final name in displayNames)
      if (name.trim().isNotEmpty) name.trim(),
  ];
  if (names.isEmpty) return null;
  if (names.length == 1) return l10n.chatRecordingSingle(names[0]);
  if (names.length == 2) return l10n.chatRecordingDouble(names[0], names[1]);
  return l10n.chatRecordingSeveral;
}

class ChatTypingController {
  ChatTypingController({
    required this.onEmit,
    required this.onChanged,
    this.emitInterval = const Duration(seconds: 2),
    this.inactivityTimeout = const Duration(seconds: 3),
    this.remoteExpiry = const Duration(seconds: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final void Function(String outingId, bool isTyping) onEmit;
  final VoidCallback onChanged;
  final Duration emitInterval;
  final Duration inactivityTimeout;
  final Duration remoteExpiry;
  final DateTime Function() _now;

  final _remote = <String, Map<String, ({String displayName, Timer timer})>>{};
  final _local =
      <String, ({bool active, DateTime? lastSentAt, Timer? inactivityTimer})>{};
  var _disposed = false;

  List<TypingParticipant> typingUsersFor(
    String outingId, {
    String? excludeUserId,
  }) {
    final users = _remote[outingId];
    if (users == null || users.isEmpty) return const [];
    return List.unmodifiable([
      for (final entry in users.entries)
        if (excludeUserId == null ||
            excludeUserId.isEmpty ||
            entry.key != excludeUserId)
          TypingParticipant(
            userId: entry.key,
            displayName: entry.value.displayName,
          ),
    ]);
  }

  void handleRemoteEvent(
    OutingChatTypingSocketEvent event, {
    String? currentUserId,
  }) {
    if (_disposed) return;
    if (currentUserId != null &&
        currentUserId.isNotEmpty &&
        event.userId == currentUserId) {
      return;
    }
    if (!event.isTyping) {
      clearRemoteUser(event.outingId, event.userId);
      return;
    }
    final outingMap = _remote.putIfAbsent(event.outingId, () => {});
    final existing = outingMap[event.userId];
    existing?.timer.cancel();
    final timer = Timer(remoteExpiry, () {
      if (_disposed) return;
      final currentMap = _remote[event.outingId];
      if (currentMap == null) return;
      if (currentMap.remove(event.userId) != null) {
        if (currentMap.isEmpty) _remote.remove(event.outingId);
        onChanged();
      }
    });
    final name = event.displayName.trim();
    outingMap[event.userId] = (displayName: name, timer: timer);
    if (existing == null || existing.displayName != name) {
      onChanged();
    }
  }

  void clearRemoteUser(String outingId, String userId) {
    if (_disposed) return;
    final outingMap = _remote[outingId];
    final removed = outingMap?.remove(userId);
    if (removed == null) return;
    removed.timer.cancel();
    if (outingMap!.isEmpty) _remote.remove(outingId);
    onChanged();
  }

  void notifyTextChanged(String outingId, String text) {
    if (_disposed) return;
    if (text.trim().isEmpty) {
      stopLocalTyping(outingId);
      return;
    }
    final previous = _local[outingId];
    previous?.inactivityTimer?.cancel();
    final inactivityTimer = Timer(inactivityTimeout, () {
      stopLocalTyping(outingId);
    });
    final now = _now();
    final shouldEmit =
        previous == null ||
        !previous.active ||
        previous.lastSentAt == null ||
        now.difference(previous.lastSentAt!) >= emitInterval;
    if (shouldEmit) {
      _local[outingId] = (
        active: true,
        lastSentAt: now,
        inactivityTimer: inactivityTimer,
      );
      onEmit(outingId, true);
    } else {
      _local[outingId] = (
        active: previous.active,
        lastSentAt: previous.lastSentAt,
        inactivityTimer: inactivityTimer,
      );
    }
  }

  void stopLocalTyping(String outingId) {
    final entry = _local.remove(outingId);
    if (entry == null) return;
    entry.inactivityTimer?.cancel();
    if (entry.active && !_disposed) {
      onEmit(outingId, false);
    }
  }

  void clearOuting(String outingId, {bool emitStop = true}) {
    if (emitStop) {
      stopLocalTyping(outingId);
    } else {
      _local.remove(outingId)?.inactivityTimer?.cancel();
    }
    final outingMap = _remote.remove(outingId);
    if (outingMap == null) return;
    for (final entry in outingMap.values) {
      entry.timer.cancel();
    }
    if (!_disposed && outingMap.isNotEmpty) {
      onChanged();
    }
  }

  void clearAll({bool emitStop = false}) {
    final localOutings = _local.keys.toList();
    for (final outingId in localOutings) {
      if (emitStop) {
        stopLocalTyping(outingId);
      } else {
        _local.remove(outingId)?.inactivityTimer?.cancel();
      }
    }
    final hadRemote = _remote.values.any((map) => map.isNotEmpty);
    for (final outingMap in _remote.values) {
      for (final entry in outingMap.values) {
        entry.timer.cancel();
      }
    }
    _remote.clear();
    if (!_disposed && hadRemote) {
      onChanged();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    clearAll(emitStop: false);
  }
}
