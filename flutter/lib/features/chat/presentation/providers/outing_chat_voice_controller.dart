import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/features/chat/data/services/chat_voice_recorder.dart';

/// Owns voice-note recording lifecycle, live elapsed timer, and waveform samples.
class OutingChatVoiceController extends ChangeNotifier {
  OutingChatVoiceController({ChatVoiceRecorder? recorder})
    : _providedRecorder = recorder;

  final ChatVoiceRecorder? _providedRecorder;
  ChatVoiceRecorder? _ownedRecorder;
  StreamSubscription<int>? _amplitudeSub;
  Timer? _tick;

  bool _isRecording = false;
  Duration _elapsed = Duration.zero;
  final _levels = <int>[];
  bool _disposed = false;

  bool get isRecording => _isRecording;
  Duration get elapsed => _elapsed;
  List<int> get levels => List.unmodifiable(_levels);

  ChatVoiceRecorder get _recorder =>
      _providedRecorder ?? (_ownedRecorder ??= RecordChatVoiceRecorder());

  Future<bool> start({VoidCallback? onMaxDuration}) async {
    if (_isRecording || _disposed) return false;
    final started = await _recorder.start(onMaxDuration: onMaxDuration);
    if (!started || _disposed) return false;
    _levels.clear();
    _elapsed = Duration.zero;
    _isRecording = true;
    await _amplitudeSub?.cancel();
    _amplitudeSub = _recorder.amplitudeStream.listen((level) {
      if (!_isRecording || _disposed) return;
      _levels.add(level);
      notifyListeners();
    });
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isRecording || _disposed) return;
      _elapsed += const Duration(seconds: 1);
      notifyListeners();
    });
    notifyListeners();
    return true;
  }

  Future<void> cancel() async {
    _tick?.cancel();
    _tick = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
    final wasRecording = _isRecording;
    _isRecording = false;
    _elapsed = Duration.zero;
    _levels.clear();
    if (wasRecording || _ownedRecorder != null || _providedRecorder != null) {
      await _recorder.cancel();
    }
    if (!_disposed && wasRecording) notifyListeners();
  }

  Future<RecordedVoiceNote?> stop() async {
    if (!_isRecording) return null;
    _tick?.cancel();
    _tick = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
    _isRecording = false;
    final note = await _recorder.stop();
    _elapsed = Duration.zero;
    _levels.clear();
    if (!_disposed) notifyListeners();
    return note;
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    unawaited(_amplitudeSub?.cancel());
    unawaited(_ownedRecorder?.dispose());
    super.dispose();
  }
}
