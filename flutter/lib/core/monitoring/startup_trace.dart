import 'package:flutter/foundation.dart';

/// Fixed stage names and elapsed times only, including device acceptance APKs.
class StartupTrace {
  StartupTrace._();

  static final _clock = Stopwatch();
  static var _started = false;

  static void start() {
    if (_started) return;
    _started = true;
    _clock.start();
  }

  static void mark(String name) {
    start();
    if (kReleaseMode &&
        const String.fromEnvironment('APP_ENV') != 'development') {
      return;
    }
    debugPrint('[Startup] $name ${_clock.elapsedMilliseconds}ms');
  }
}
