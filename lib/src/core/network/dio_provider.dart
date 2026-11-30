import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/controllers/auth_controller.dart';
import '../storage/token_storage.dart';
import 'auth_interceptor.dart';
import 'connection_status.dart';
import 'connectivity_interceptor.dart';

/// The backend address from `.env` (loaded in main()).
final baseUrlProvider = Provider<String>((ref) {
  final url = dotenv.env['BASE_URL']?.trim();
  if (url == null || url.isEmpty) {
    throw StateError(
      'BASE_URL is not set. Copy .env.example to .env and fill in BASE_URL '
      '(see the comments in .env.example for which address to use).',
    );
  }
  return url;
});

/// Whether the server works, as far as its /health shows. Without the shared
/// Dio's interceptors, so a check can't end a session or start another check.
final serverHealthCheckProvider = Provider<Future<bool> Function()>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: ref.watch(baseUrlProvider),
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 5),
  ));
  ref.onDispose(dio.close);
  return () async {
    try {
      final body = (await dio.get<Object?>('/health')).data;
      return body is Map && body['status'] == 'healthy';
    } on DioException catch (e) {
      // A 4xx says nothing about the server's health.
      return (e.response?.statusCode ?? 500) < 500;
    }
  };
});

/// The one HTTP client every repository uses. It sends the login token,
/// signs the user out when the backend says the session has ended (the
/// router then shows the login page), and notices when the server can or
/// can't be reached (the sync starts again when it can).
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: ref.watch(baseUrlProvider),
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    contentType: Headers.jsonContentType,
  ));

  dio.interceptors
    ..add(AuthInterceptor(
      tokenStorage: ref.watch(tokenStorageProvider),
      onUnauthorized: () =>
          ref.read(authControllerProvider.notifier).onSessionExpired(),
      isServerHealthy: () => ref.read(serverHealthCheckProvider)(),
    ))
    ..add(ConnectivityInterceptor(
      onOnline: () => ref.read(connectionStatusProvider.notifier).reportOnline(),
      onOffline: () =>
          ref.read(connectionStatusProvider.notifier).reportOffline(),
    ));

  ref.onDispose(dio.close);
  return dio;
});
