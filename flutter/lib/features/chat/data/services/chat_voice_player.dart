import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/media/media_reference.dart';
import 'package:yalla_5roga/core/media/media_url_resolver.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_audio_cache.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_diagnostics.dart';

enum VoicePlaybackError { unavailable, networkFailed, playbackFailed }

@immutable
class VoicePlaybackState {
  const VoicePlaybackState({
    this.activeMessageId,
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.error,
    this.errorMessageId,
  });

  final String? activeMessageId;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;
  final VoicePlaybackError? error;
  final String? errorMessageId;

  bool isActiveFor(String messageId) => activeMessageId == messageId;
  bool hasErrorFor(String messageId) =>
      error != null && errorMessageId == messageId;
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
    ChatVoiceAudioCache? audioCache,
    Future<String?> Function(String reference, {bool forceRefresh})? resolveUrl,
    String? Function()? uidProvider,
    this._downloadDio,
  }) : _player = player ?? AudioPlayer(),
       _audioCache = audioCache ?? ChatVoiceAudioCache.active,
       _resolveUrl = resolveUrl ?? _defaultResolveUrl,
       _uidProvider =
           uidProvider ?? (() => MediaUrlResolver.active?.currentUserId) {
    unawaited(_configureAudioContext());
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
      final finishedId = _state.value.activeMessageId;
      if (finishedId != null) {
        ChatVoiceDiagnostics.log(
          stage: 'playback_complete',
          messageId: finishedId,
        );
      }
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

  static Future<String?> _defaultResolveUrl(
    String reference, {
    bool forceRefresh = false,
  }) async {
    final resolver = MediaUrlResolver.active;
    if (resolver != null) {
      return resolver.resolveFreshReference(
        reference,
        forceRefresh: forceRefresh,
      );
    }
    return isMediaReference(reference) ? null : reference;
  }

  final AudioPlayer _player;
  final ChatVoiceAudioCache? _audioCache;
  final Future<String?> Function(String reference, {bool forceRefresh})
  _resolveUrl;
  final String? Function() _uidProvider;
  final Dio? _downloadDio;
  final _state = ValueNotifier<VoicePlaybackState>(const VoicePlaybackState());

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  int _requestGeneration = 0;
  bool _disposed = false;

  @override
  ValueListenable<VoicePlaybackState> get state => _state;

  Future<void> _configureAudioContext() async {
    try {
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransient,
          ),
          iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
        ),
      );
    } catch (_) {
      // Safe fallback in unit tests or platforms without audio context support.
    }
  }

  @override
  Future<void> toggle({
    required String messageId,
    String? audioUrl,
    String? localPath,
    int? fallbackDurationMs,
  }) async {
    if (_disposed) return;
    final current = _state.value;
    if (current.isActiveFor(messageId)) {
      if (current.isPlaying) {
        await _player.pause();
      } else {
        await _player.resume();
      }
      return;
    }

    final gen = ++_requestGeneration;
    await _player.stop();
    if (_disposed || gen != _requestGeneration) return;

    final fallback = Duration(milliseconds: fallbackDurationMs ?? 0);
    _state.value = VoicePlaybackState(
      activeMessageId: messageId,
      isLoading: true,
      duration: fallback,
    );

    Source? source;
    VoicePlaybackError failure = VoicePlaybackError.unavailable;
    final assetId = audioUrl == null ? null : parseMediaId(audioUrl);
    ChatVoiceDiagnostics.log(
      stage: 'playback_start',
      messageId: messageId,
      mediaId: assetId,
      durationMs: fallbackDurationMs,
    );
    try {
      if (localPath != null && localPath.isNotEmpty) {
        final localFile = File(localPath);
        if (await localFile.exists() && await localFile.length() > 16) {
          source = DeviceFileSource(localPath);
        }
      }
      if (source == null && audioUrl != null && audioUrl.isNotEmpty) {
        final cache = _audioCache;
        final uid = _uidProvider();
        if (assetId != null && cache != null && uid != null && uid.isNotEmpty) {
          final cached = await cache.getCached(uid, assetId);
          if (_disposed || gen != _requestGeneration) return;
          if (cached != null) {
            ChatVoiceDiagnostics.log(
              stage: 'playback_cache_hit',
              messageId: messageId,
              mediaId: assetId,
            );
            source = DeviceFileSource(cached.path);
          } else {
            final downloaded = await _downloadWithRefresh(
              cache: cache,
              uid: uid,
              assetId: assetId,
              reference: audioUrl,
              messageId: messageId,
            );
            if (_disposed || gen != _requestGeneration) return;
            source = downloaded == null
                ? null
                : DeviceFileSource(downloaded.path);
          }
        } else {
          final resolved = await _resolveUrl(audioUrl, forceRefresh: false);
          if (_disposed || gen != _requestGeneration) return;
          if (resolved != null && resolved.isNotEmpty) {
            source = UrlSource(resolved);
          }
        }
      }
    } on DioException catch (error) {
      if (_disposed || gen != _requestGeneration) return;
      failure = VoicePlaybackError.networkFailed;
      ChatVoiceDiagnostics.log(
        stage: 'playback_error',
        messageId: messageId,
        mediaId: assetId,
        statusCode: error.response?.statusCode,
        errorCode: 'network_failed',
      );
      source = null;
    } catch (error) {
      if (_disposed || gen != _requestGeneration) return;
      failure = VoicePlaybackError.playbackFailed;
      ChatVoiceDiagnostics.log(
        stage: 'playback_error',
        messageId: messageId,
        mediaId: assetId,
        errorCode: error.runtimeType.toString(),
      );
      source = null;
    }

    if (_disposed || gen != _requestGeneration) return;
    if (source == null) {
      ChatVoiceDiagnostics.log(
        stage: 'playback_error',
        messageId: messageId,
        mediaId: assetId,
        errorCode: failure.name,
      );
      _state.value = VoicePlaybackState(
        error: failure,
        errorMessageId: messageId,
      );
      return;
    }
    try {
      await _player.play(source);
    } catch (error) {
      if (_disposed || gen != _requestGeneration) return;
      ChatVoiceDiagnostics.log(
        stage: 'playback_error',
        messageId: messageId,
        mediaId: assetId,
        errorCode: error.runtimeType.toString(),
      );
      _state.value = VoicePlaybackState(
        error: VoicePlaybackError.playbackFailed,
        errorMessageId: messageId,
      );
    }
  }

  Future<File?> _downloadWithRefresh({
    required ChatVoiceAudioCache cache,
    required String uid,
    required String assetId,
    required String reference,
    required String messageId,
  }) async {
    final url = await _resolveUrl(reference, forceRefresh: false);
    if (url == null || url.isEmpty) return null;
    try {
      final file = await cache.downloadAndCache(
        uid: uid,
        assetId: assetId,
        url: url,
        dio: _downloadDio,
      );
      ChatVoiceDiagnostics.log(
        stage: 'playback_downloaded',
        messageId: messageId,
        mediaId: assetId,
      );
      return file;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status != 401 && status != 403) rethrow;
      ChatVoiceDiagnostics.log(
        stage: 'playback_url_refreshed',
        messageId: messageId,
        mediaId: assetId,
        statusCode: status,
      );
      final freshUrl = await _resolveUrl(reference, forceRefresh: true);
      if (freshUrl == null || freshUrl.isEmpty) rethrow;
      return cache.downloadAndCache(
        uid: uid,
        assetId: assetId,
        url: freshUrl,
        dio: _downloadDio,
      );
    }
  }

  @override
  Future<void> seek(String messageId, Duration position) async {
    final current = _state.value;
    if (!current.isActiveFor(messageId)) return;
    final target = current.duration > Duration.zero
        ? Duration(
            milliseconds: position.inMilliseconds.clamp(
              0,
              current.duration.inMilliseconds,
            ),
          )
        : (position < Duration.zero ? Duration.zero : position);
    await _player.seek(target);
    if (_disposed || !_state.value.isActiveFor(messageId)) return;
    final latest = _state.value;
    _state.value = VoicePlaybackState(
      activeMessageId: latest.activeMessageId,
      isPlaying: latest.isPlaying,
      isLoading: latest.isLoading,
      position: target,
      duration: latest.duration,
    );
  }

  @override
  Future<void> stop() async {
    _requestGeneration++;
    await _player.stop();
    if (!_disposed) _state.value = const VoicePlaybackState();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _requestGeneration++;
    await _positionSub?.cancel();
    await _durationSub?.cancel();
    await _completeSub?.cancel();
    await _playerStateSub?.cancel();
    await _player.dispose();
    _state.dispose();
  }
}
