import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

class RecordedVoiceNote {
  const RecordedVoiceNote({
    required this.path,
    required this.durationMs,
    required this.waveform,
  });

  final String path;
  final int durationMs;
  final List<int> waveform;
}

abstract class ChatVoiceRecorder {
  Stream<int> get amplitudeStream;
  Future<bool> start({void Function()? onMaxDuration});
  Future<RecordedVoiceNote?> stop();
  Future<void> cancel();
  Future<void> dispose();
}

/// Real device recorder backed by `record` (AAC/M4A 64 kbps).
class RecordChatVoiceRecorder implements ChatVoiceRecorder {
  RecordChatVoiceRecorder({AudioRecorder? recorder})
    : _recorder = recorder ?? AudioRecorder();

  static const int minDurationMs = 500;
  static const int maxDurationMs = 300_000;
  static const int waveformBars = 32;

  final AudioRecorder _recorder;
  final _amplitudeController = StreamController<int>.broadcast();
  final _samples = <int>[];
  Timer? _sampleTimer;
  Timer? _maxTimer;
  DateTime? _startedAt;
  String? _activePath;
  bool _recording = false;

  @override
  Stream<int> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<bool> start({void Function()? onMaxDuration}) async {
    if (_recording) return true;
    final status = await Permission.microphone.request();
    if (!status.isGranted) return false;
    final tempDir = await getTemporaryDirectory();
    final path =
        '${tempDir.path}${Platform.pathSeparator}yalla_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
    _samples.clear();
    _activePath = path;
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: path,
    );
    _recording = true;
    _startedAt = DateTime.now();
    _sampleTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      if (!_recording) return;
      try {
        final amp = await _recorder.getAmplitude();
        // dBFS typically ranges from -60 (quiet) to 0 (peak).
        final normalized = (((amp.current + 55) / 55) * 100).round().clamp(
          8,
          100,
        );
        _samples.add(normalized);
        if (!_amplitudeController.isClosed) {
          _amplitudeController.add(normalized);
        }
      } catch (_) {
        // Ignore transient meter failures while recording continues.
      }
    });
    _maxTimer = Timer(const Duration(milliseconds: maxDurationMs), () {
      if (_recording) onMaxDuration?.call();
    });
    return true;
  }

  @override
  Future<RecordedVoiceNote?> stop() async {
    if (!_recording) return null;
    _recording = false;
    _sampleTimer?.cancel();
    _maxTimer?.cancel();
    final elapsed = DateTime.now().difference(_startedAt ?? DateTime.now());
    final path = await _recorder.stop() ?? _activePath;
    _activePath = null;
    if (path == null || path.isEmpty) return null;
    if (elapsed.inMilliseconds < minDurationMs) {
      await _deleteQuietly(path);
      return null;
    }
    return RecordedVoiceNote(
      path: path,
      durationMs: elapsed.inMilliseconds.clamp(minDurationMs, maxDurationMs),
      waveform: downsampleWaveform(_samples, waveformBars),
    );
  }

  @override
  Future<void> cancel() async {
    _recording = false;
    _sampleTimer?.cancel();
    _maxTimer?.cancel();
    final path = _activePath;
    _activePath = null;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Best-effort cleanup.
    }
    if (path != null) await _deleteQuietly(path);
    _samples.clear();
  }

  @override
  Future<void> dispose() async {
    await cancel();
    await _amplitudeController.close();
    await _recorder.dispose();
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Ignore temp file deletion issues.
    }
  }

  static List<int> downsampleWaveform(List<int> raw, int targetCount) {
    if (raw.isEmpty) {
      return List<int>.generate(
        targetCount,
        (i) => 22 + ((i * 19 + 7) % 52),
        growable: false,
      );
    }
    if (raw.length == targetCount) return List<int>.of(raw);
    final result = <int>[];
    final step = raw.length / targetCount;
    for (var i = 0; i < targetCount; i++) {
      final start = (i * step).floor();
      final end = ((i + 1) * step).ceil().clamp(start + 1, raw.length);
      var sum = 0;
      for (var j = start; j < end; j++) {
        sum += raw[j];
      }
      result.add((sum / (end - start)).round().clamp(10, 100));
    }
    return result;
  }
}
