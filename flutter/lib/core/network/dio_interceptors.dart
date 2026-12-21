import 'package:dio/dio.dart';
import 'package:yalla_5roga/core/error/exception_mapper.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';

const publicReadKey = "publicRead";
const expectedUserIdKey = "expectedFirebaseUserId";
const authRetriedKey = "authRetried";

typedef IdTokenProvider = Future<String?> Function({bool forceRefresh});

/// Attaches `Authorization: Bearer <Firebase ID token>` on every request.
///
/// The backend must verify this token and derive the user UID from it —
/// never trust a client-supplied identity field.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({this.tokenProvider, this.currentUserId});

  final String? Function()? currentUserId;
  final IdTokenProvider? tokenProvider;

  bool _sessionMatches(RequestOptions options) {
    return !options.extra.containsKey(expectedUserIdKey) ||
        currentUserId?.call() == options.extra[expectedUserIdKey];
  }

  DioException _sessionChanged(RequestOptions options) => DioException(
    requestOptions: options,
    type: DioExceptionType.cancel,
    error: const AuthException('Account changed'),
  );
  Dio? _dio;
  final _refreshes = <String?, Future<String?>>{};
  final _reads = <String?, Future<String?>>{};

  Future<String?> _read(IdTokenProvider provider) {
    final uid = currentUserId?.call();
    return _reads.putIfAbsent(
      uid,
      () => Future.sync(provider).whenComplete(() {
        _reads.remove(uid);
      }),
    );
  }

  Future<String?> _refresh(IdTokenProvider provider) {
    final uid = currentUserId?.call();
    return _refreshes.putIfAbsent(
      uid,
      () => Future.sync(() => provider(forceRefresh: true)).whenComplete(() {
        _refreshes.remove(uid);
      }),
    );
  }

  /// Must be called once after the owning Dio instance is constructed.
  void bind(Dio dio) => _dio = dio;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // A redirect or absolute URL must never carry Firebase credentials away
    // from the server selected at app startup.
    final api = _dio?.options.baseUrl;
    if (api != null && api.isNotEmpty) {
      final target = options.uri;
      if (target.userInfo.isNotEmpty ||
          (target.scheme != 'https' && target.scheme != 'http') ||
          target.origin != Uri.parse(api).origin) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
            error: const AuthException('Unexpected API origin'),
          ),
        );
        return;
      }
      options.followRedirects = false;
    }
    if (options.extra[publicReadKey] == true) {
      handler.next(options);
      return;
    }
    final readUserId = currentUserId;
    if (readUserId != null) {
      options.extra.putIfAbsent(expectedUserIdKey, readUserId);
    }
    if (!_sessionMatches(options)) {
      handler.reject(_sessionChanged(options), true);
      return;
    }
    final provider = tokenProvider;
    if (provider == null) {
      handler.next(options);
      return;
    }

    if (options.extra[authRetriedKey] == true) {
      handler.next(options);
      return;
    }
    _read(provider)
        .then((token) {
          if (!_sessionMatches(options)) {
            handler.reject(_sessionChanged(options), true);
            return;
          }
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        })
        .catchError((Object error, StackTrace stackTrace) {
          // Public endpoints can still proceed. Authenticated endpoints will
          // return a 401, which this interceptor handles below.
          if (_sessionMatches(options)) {
            handler.next(options);
          } else {
            handler.reject(_sessionChanged(options), true);
          }
        });
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final options = response.requestOptions;
    if (options.extra[publicReadKey] != true && !_sessionMatches(options)) {
      handler.reject(_sessionChanged(options), true);
      return;
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    if (options.extra[publicReadKey] != true && !_sessionMatches(options)) {
      handler.next(_sessionChanged(options));
      return;
    }
    final statusCode = err.response?.statusCode;
    final alreadyRetried = options.extra[authRetriedKey] == true;
    final provider = tokenProvider;
    final dio = _dio;
    if (err.requestOptions.extra[publicReadKey] == true ||
        err.requestOptions.extra['skip_request_telemetry'] == true ||
        err.requestOptions.path.contains('/auth/whatsapp') ||
        err.requestOptions.path.contains('/auth/recovery/') ||
        err.requestOptions.path.endsWith('/auth/login') ||
        err.requestOptions.path.endsWith('/auth/signup') ||
        err.requestOptions.path.endsWith('/users/sync') ||
        statusCode != 401 ||
        alreadyRetried ||
        provider == null ||
        dio == null) {
      handler.next(err);
      return;
    }

    String? token;
    try {
      token = await _refresh(provider);
    } catch (_) {
      // Refresh failure keeps the original API error for the same session.
    }
    if (!_sessionMatches(options)) {
      handler.next(_sessionChanged(options));
      return;
    }
    if (token == null || token.isEmpty) {
      handler.next(err);
      return;
    }
    // Refresh the session for the next request, but never replay a write.
    if (options.method != 'GET' && options.method != 'HEAD') {
      handler.next(err);
      return;
    }
    options.extra[authRetriedKey] = true;
    options.headers['Authorization'] = 'Bearer $token';
    try {
      handler.resolve(await dio.fetch<dynamic>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }
}

class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final AppException exception = ExceptionMapper.appExceptionFromDio(err);

    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: exception,
        message: exception.message,
      ),
    );
  }
}
