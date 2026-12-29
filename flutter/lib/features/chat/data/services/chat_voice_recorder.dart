import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:yalla_5roga/core/media/media_upload_service.dart';

enum VoiceRecordingError {
  permissionDenied,
  permissionPermanentlyDenied,
  initFailed,
  tooShort,
  emptyFile,
  fileTooLarge,
  interrupted,
}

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
  VoiceRecordingError? get lastError => null;
  Future<bool> start({
    void Function()? onMaxDuration,
    void Function()? onInterrupted,
  });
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
  static const int minFileBytes = 17;
  static const int waveformBars = 32;
  static const String tempFilePrefix = 'yalla_voice_';

  final AudioRecorder _recorder;
  final _amplitudeController = StreamController<int>.broadcast();
  final _samples = <int>[];
  final _stopwatch = Stopwatch();
  StreamSubscription<RecordState>? _stateSub;
  Timer? _sampleTimer;
  Timer? _maxTimer;
  String? _activePath;
  bool _starting = false;
  bool _recording = false;
  bool _stoppingIntentionally = false;
  VoiceRecordingError? _lastError;

  @override
  Stream<int> get amplitudeStream => _amplitudeController.stream;

  @override
  VoiceRecordingError? get lastError => _lastError;

  @override
  Future<bool> start({
    void Function()? onMaxDuration,
    void Function()? onInterrupted,
  }) async {
    if (_recording || _starting) return _recording;
    _starting = true;
    _lastError = null;
    _stoppingIntentionally = false;
    String? path;
    try {
      final status = await Permission.microphone.request();
      if (status.isPermanentlyDenied) {
        _lastError = VoiceRecordingError.permissionPermanentlyDenied;
        return false;
      }
      if (!status.isGranted) {
        _lastError = VoiceRecordingError.permissionDenied;
        return false;
      }
      final tempDir = await getTemporaryDirectory();
      path =
          '${tempDir.path}${Platform.pathSeparator}$tempFilePrefix${DateTime.now().microsecondsSinceEpoch}.m4a';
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
      _stopwatch
        ..reset()
        ..start();
      await _stateSub?.cancel();
      _stateSub = _recorder.onStateChanged().listen((state) {
        if (!_recording || _stoppingIntentionally) return;
        if (state == RecordState.stop) {
          _lastError = VoiceRecordingError.interrupted;
          unawaited(_handleInterruption(onInterrupted));
        }
      });
      _sampleTimer = Timer.periodic(const Duration(milliseconds: 100), (
        _,
      ) async {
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
    } catch (_) {
      _lastError = VoiceRecordingError.initFailed;
      _recording = false;
      _stopwatch.stop();
      _sampleTimer?.cancel();
      _maxTimer?.cancel();
      await _stateSub?.cancel();
      _stateSub = null;
      _activePath = null;
      if (path != null) await _deleteQuietly(path);
      return false;
    } finally {
      _starting = false;
    }
  }

  Future<void> _handleInterruption(void Function()? onInterrupted) async {
    if (!_recording) return;
    _recording = false;
    _stopwatch.stop();
    _sampleTimer?.cancel();
    _maxTimer?.cancel();
    await _stateSub?.cancel();
    _stateSub = null;
    final path = _activePath;
    _activePath = null;
    _samples.clear();
    if (path != null) await _deleteQuietly(path);
    onInterrupted?.call();
  }

  @override
  Future<RecordedVoiceNote?> stop() async {
    if (!_recording) return null;
    _stoppingIntentionally = true;
    _recording = false;
    _stopwatch.stop();
    final elapsedMs = _stopwatch.elapsedMilliseconds;
    _sampleTimer?.cancel();
    _maxTimer?.cancel();
    await _stateSub?.cancel();
    _stateSub = null;
    String? path;
    try {
      path = await _recorder.stop() ?? _activePath;
    } catch (_) {
      path = _activePath;
    } finally {
      _activePath = null;
      _stoppingIntentionally = false;
    }
    if (path == null || path.isEmpty) {
      _lastError = VoiceRecordingError.emptyFile;
      return null;
    }
    if (elapsedMs < minDurationMs) {
      _lastError = VoiceRecordingError.tooShort;
      await _deleteQuietly(path);
      return null;
    }
    try {
      final file = File(path);
      if (!await file.exists()) {
        _lastError = VoiceRecordingError.emptyFile;
        return null;
      }
      final size = await file.length();
      if (size < minFileBytes) {
        _lastError = VoiceRecordingError.emptyFile;
        await _deleteQuietly(path);
        return null;
      }
      if (size > MediaUploadService.maxAudioUploadBytes) {
        _lastError = VoiceRecordingError.fileTooLarge;
        await _deleteQuietly(path);
        return null;
      }
    } catch (_) {
      _lastError = VoiceRecordingError.emptyFile;
      await _deleteQuietly(path);
      return null;
    }
    _lastError = null;
    return RecordedVoiceNote(
      path: path,
      durationMs: elapsedMs.clamp(minDurationMs, maxDurationMs),
      waveform: downsampleWaveform(_samples, waveformBars),
    );
  }

  @override
  Future<void> cancel() async {
    _stoppingIntentionally = true;
    _recording = false;
    _stopwatch.stop();
    _sampleTimer?.cancel();
    _maxTimer?.cancel();
    await _stateSub?.cancel();
    _stateSub = null;
    final path = _activePath;
    _activePath = null;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Best-effort cleanup.
    } finally {
      _stoppingIntentionally = false;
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

  static Future<void> cleanupStaleTempFiles({
    Set<String> keepPaths = const {},
    Duration maxAge = const Duration(hours: 24),
  }) async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return;
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in tempDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.lastOrNull ?? '';
        if (!name.startsWith(tempFilePrefix) || !name.endsWith('.m4a')) {
          continue;
        }
        if (keepPaths.contains(entity.path)) continue;
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {
          // Ignore individual file errors.
        }
      }
    } catch (_) {
      // Best-effort temp cleanup.
    }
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
