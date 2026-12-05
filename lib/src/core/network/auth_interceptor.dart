import 'package:dio/dio.dart';

import '../storage/token_storage.dart';

/// Adds the login token to every API request, and ends the session when the
/// backend rejects it (401), as the paper describes in III-D.
///
/// The backend also answers 401 when its database is down, so a 401 only
/// counts while the server is healthy.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.tokenStorage,
    required this.onUnauthorized,
    required this.isServerHealthy,
  });

  final TokenStorage tokenStorage;

  /// Called after a rejected token is deleted, e.g. to show the login page.
  final void Function() onUnauthorized;

  final Future<bool> Function() isServerHealthy;

  // Login and registration don't need a token. Sending a stale one there could
  // make a wrong-password 401 look like an expired session.
  static const _publicPaths = {'/auth/login', '/auth/register'};

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_publicPaths.contains(options.path)) {
      final token = await tokenStorage.read();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode != 401) return handler.next(err);
    if (!await isServerHealthy()) return handler.next(_serverProblem(err));

    // Only a request that carried a token can mean "your session expired".
    if (err.requestOptions.headers.containsKey('Authorization')) {
      await tokenStorage.delete();
      onUnauthorized();
    }
    handler.next(err);
  }

  static DioException _serverProblem(DioException err) => DioException(
        requestOptions: err.requestOptions,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: err.requestOptions,
          statusCode: 500,
          data: const {
            'error': 'The server is having problems. Please try again later.',
          },
        ),
      );
}
