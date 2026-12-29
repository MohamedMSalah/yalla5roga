import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_recorder.dart';

/// Owns voice-note recording lifecycle, live elapsed timer, and waveform samples.
class OutingChatVoiceController extends ChangeNotifier {
  OutingChatVoiceController({ChatVoiceRecorder? recorder})
    : _providedRecorder = recorder;

  static const Duration _tickInterval = Duration(milliseconds: 250);
  static const Duration _heartbeatInterval = Duration(seconds: 3);

  final ChatVoiceRecorder? _providedRecorder;
  ChatVoiceRecorder? _ownedRecorder;
  StreamSubscription<int>? _amplitudeSub;
  Timer? _tick;
  final _stopwatch = Stopwatch();
  Duration _lastHeartbeatAt = Duration.zero;

  bool _isRecording = false;
  Duration _elapsed = Duration.zero;
  final _levels = <int>[];
  bool _disposed = false;
  int _session = 0;
  VoiceRecordingError? _lastError;

  bool get isRecording => _isRecording;
  Duration get elapsed => _elapsed;
  List<int> get levels => List.unmodifiable(_levels);
  VoiceRecordingError? get lastError =>
      _lastError ?? _currentRecorderOrNull?.lastError;

  ChatVoiceRecorder? get _currentRecorderOrNull =>
      _providedRecorder ?? _ownedRecorder;

  ChatVoiceRecorder get _recorder =>
      _providedRecorder ?? (_ownedRecorder ??= RecordChatVoiceRecorder());

  Future<bool> start({
    VoidCallback? onMaxDuration,
    VoidCallback? onHeartbeat,
    VoidCallback? onInterrupted,
  }) async {
    if (_isRecording || _disposed) return false;
    final session = ++_session;
    _lastError = null;
    final started = await _recorder.start(
      onMaxDuration: onMaxDuration,
      onInterrupted: () {
        if (_disposed || session != _session) return;
        _lastError = _recorder.lastError ?? VoiceRecordingError.interrupted;
        _stopTimersAndReset();
        notifyListeners();
        onInterrupted?.call();
      },
    );
    if (_disposed || session != _session) {
      if (started) {
        await _recorder.cancel();
      }
      return false;
    }
    if (!started) {
      _lastError = _recorder.lastError;
      return false;
    }
    _levels.clear();
    _elapsed = Duration.zero;
    _lastHeartbeatAt = Duration.zero;
    _isRecording = true;
    _stopwatch
      ..reset()
      ..start();
    await _amplitudeSub?.cancel();
    _amplitudeSub = _recorder.amplitudeStream.listen((level) {
      if (!_isRecording || _disposed || session != _session) return;
      _levels.add(level);
      notifyListeners();
    });
    _tick?.cancel();
    _tick = Timer.periodic(_tickInterval, (_) {
      if (!_isRecording || _disposed || session != _session) return;
      final now = _stopwatch.elapsed;
      final secondChanged = now.inSeconds != _elapsed.inSeconds;
      if (onHeartbeat != null && now - _lastHeartbeatAt >= _heartbeatInterval) {
        _lastHeartbeatAt = now;
        onHeartbeat();
      }
      if (secondChanged) {
        _elapsed = Duration(seconds: now.inSeconds);
        notifyListeners();
      }
    });
    notifyListeners();
    return true;
  }

  void _stopTimersAndReset() {
    _stopwatch.stop();
    _tick?.cancel();
    _tick = null;
    unawaited(_amplitudeSub?.cancel());
    _amplitudeSub = null;
    _isRecording = false;
    _elapsed = Duration.zero;
    _lastHeartbeatAt = Duration.zero;
    _levels.clear();
  }

  Future<void> cancel() async {
    _session++;
    final wasRecording = _isRecording;
    _stopTimersAndReset();
    if (wasRecording || _ownedRecorder != null || _providedRecorder != null) {
      await _recorder.cancel();
    }
    if (!_disposed && wasRecording) notifyListeners();
  }

  Future<RecordedVoiceNote?> stop() async {
    if (!_isRecording) return null;
    _session++;
    _stopTimersAndReset();
    final note = await _recorder.stop();
    _lastError = note == null ? _recorder.lastError : null;
    if (!_disposed) notifyListeners();
    return note;
  }

  @override
  void dispose() {
    _disposed = true;
    _session++;
    _stopTimersAndReset();
    unawaited(_ownedRecorder?.dispose());
    super.dispose();
  }
}
