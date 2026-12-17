import 'dart:async';

/// A timeout ends only the caller's wait. Native initialization may still
/// complete, so a retry must join it until it actually succeeds or fails.
class StartupTask<T> {
  Future<T>? _work;

  Future<T> run(Future<T> Function() start, Duration timeout) {
    final work = _work ??= Future<T>.sync(start).onError<Object>((e, stack) {
      _work = null;
      Error.throwWithStackTrace(e, stack);
    });
    return work.timeout(timeout);
  }
}
