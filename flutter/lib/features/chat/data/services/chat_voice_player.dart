import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/media/media_url_resolver.dart';

@immutable
class VoicePlaybackState {
  const VoicePlaybackState({
    this.activeMessageId,
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final String? activeMessageId;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;

  bool isActiveFor(String messageId) => activeMessageId == messageId;
}

abstract class ChatVoicePlayer {
  ValueListenable<VoicePlaybackState> get state;
  Future<void> toggle({
    required String messageId,
    String? audioUrl,
    String? localPath,
    int? fallbackDurationMs,
  });
  Future<void> seek(String messageId, Duration position);
  Future<void> stop();
  Future<void> dispose();
}

/// Shared coordinator ensuring only one voice bubble plays at a time.
class AudioPlayersChatVoicePlayer implements ChatVoicePlayer {
  AudioPlayersChatVoicePlayer({
    AudioPlayer? player,
    Future<String?> Function(String reference)? resolveUrl,
  }) : _player = player ?? AudioPlayer(),
       _resolveUrl =
           resolveUrl ??
           ((ref) async =>
               MediaUrlResolver.active?.resolveReference(ref) ?? ref) {
    _positionSub = _player.onPositionChanged.listen((position) {
      final current = _state.value;
      if (current.activeMessageId == null) return;
      _state.value = VoicePlaybackState(
        activeMessageId: current.activeMessageId,
        isPlaying: current.isPlaying,
        isLoading: false,
        position: position,
        duration: current.duration,
      );
    });
    _durationSub = _player.onDurationChanged.listen((duration) {
      final current = _state.value;
      if (current.activeMessageId == null || duration <= Duration.zero) return;
      _state.value = VoicePlaybackState(
        activeMessageId: current.activeMessageId,
        isPlaying: current.isPlaying,
        isLoading: current.isLoading,
        position: current.position,
        duration: duration,
      );
    });
    _completeSub = _player.onPlayerComplete.listen((_) {
      _state.value = const VoicePlaybackState();
    });
    _playerStateSub = _player.onPlayerStateChanged.listen((playerState) {
      final current = _state.value;
      if (current.activeMessageId == null) return;
      _state.value = VoicePlaybackState(
        activeMessageId: current.activeMessageId,
        isPlaying: playerState == PlayerState.playing,
        isLoading: false,
        position: current.position,
        duration: current.duration,
      );
    });
  }

  final AudioPlayer _player;
  final Future<String?> Function(String reference) _resolveUrl;
  final _state = ValueNotifier<VoicePlaybackState>(const VoicePlaybackState());

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<PlayerState>? _playerStateSub;

  @override
  ValueListenable<VoicePlaybackState> get state => _state;

  @override
  Future<void> toggle({
    required String messageId,
    String? audioUrl,
    String? localPath,
    int? fallbackDurationMs,
  }) async {
    final current = _state.value;
    if (current.isActiveFor(messageId)) {
      if (current.isPlaying) {
        await _player.pause();
      } else {
        await _player.resume();
      }
      return;
    }

    await _player.stop();
    final fallback = Duration(milliseconds: fallbackDurationMs ?? 0);
    _state.value = VoicePlaybackState(
      activeMessageId: messageId,
      isLoading: true,
      duration: fallback,
    );

    Source? source;
    if (localPath != null && localPath.isNotEmpty) {
      source = DeviceFileSource(localPath);
    } else if (audioUrl != null && audioUrl.isNotEmpty) {
      final resolved = await _resolveUrl(audioUrl);
      if (resolved != null && resolved.isNotEmpty) {
        source = UrlSource(resolved);
      }
    }
    if (source == null) {
      _state.value = const VoicePlaybackState();
      return;
    }
    try {
      await _player.play(source);
    } catch (_) {
      _state.value = const VoicePlaybackState();
    }
  }

  @override
  Future<void> seek(String messageId, Duration position) async {
    if (!_state.value.isActiveFor(messageId)) return;
    await _player.seek(position);
    final current = _state.value;
    _state.value = VoicePlaybackState(
      activeMessageId: current.activeMessageId,
      isPlaying: current.isPlaying,
      isLoading: current.isLoading,
      position: position,
      duration: current.duration,
    );
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _state.value = const VoicePlaybackState();
  }

  @override
  Future<void> dispose() async {
    await _positionSub?.cancel();
    await _durationSub?.cancel();
    await _completeSub?.cancel();
    await _playerStateSub?.cancel();
    await _player.dispose();
    _state.dispose();
  }
}
