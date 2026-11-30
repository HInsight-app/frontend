import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hinsight/core.dart';
import 'package:hinsight/src/core/network/auth_interceptor.dart';
import 'package:hinsight/src/features/auth/auth.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_http_adapter.dart';

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  test('an empty BASE_URL fails with a message saying how to fix it', () {
    dotenv.loadFromString(envString: 'BASE_URL=');

    expect(
      () => container.read(baseUrlProvider),
      throwsA(isA<StateError>().having(
        (e) => e.message,
        'message',
        contains('.env.example'),
      )),
    );
  });

  test('gives up on a server that hangs after 15 seconds', () {
    dotenv.loadFromString(envString: 'BASE_URL=http://10.0.2.2:8080');

    expect(container.read(dioProvider).options.receiveTimeout,
        const Duration(seconds: 15));
  });

  test('the server counts as in trouble only when /health shows it', () async {
    final backend = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var reply = (200, '{"status":"healthy"}');
    backend.listen((request) {
      expect(request.uri.path, '/health');
      request.response
        ..statusCode = reply.$1
        ..headers.contentType = ContentType.json
        ..write(reply.$2);
      request.response.close();
    });
    dotenv.loadFromString(envString: 'BASE_URL=http://127.0.0.1:${backend.port}');
    final healthy = container.read(serverHealthCheckProvider);

    expect(await healthy(), isTrue);
    reply = (500, '{"status":"unhealthy","error":"database unreachable"}');
    expect(await healthy(), isFalse);
    reply = (200, '"Log in to Wi-Fi"');
    expect(await healthy(), isFalse);
    reply = (404, '{"message":"Not Found"}');
    expect(await healthy(), isTrue, reason: 'no /health: nothing to go by');

    await backend.close(force: true);
    expect(await healthy(), isFalse);
  });

  test('the shared Dio uses BASE_URL and the auth interceptor', () {
    dotenv.loadFromString(envString: 'BASE_URL=http://10.0.2.2:8080');

    final dio = container.read(dioProvider);

    expect(dio.options.baseUrl, 'http://10.0.2.2:8080');
    expect(dio.interceptors.whereType<AuthInterceptor>(), hasLength(1));
  });

  test('a 401 from the backend signs the user out', () async {
    dotenv.loadFromString(envString: 'BASE_URL=http://10.0.2.2:8080');
    FlutterSecureStorage.setMockInitialValues({TokenStorage.tokenKey: 'old'});
    final signedIn = ProviderContainer(overrides: [
      authRepositoryProvider
          .overrideWithValue(FakeAuthRepository(savedUser: testUser)),
      serverHealthCheckProvider.overrideWithValue(() async => true),
    ]);
    addTearDown(signedIn.dispose);
    expect(await signedIn.read(authControllerProvider.future), testUser);

    final dio = signedIn.read(dioProvider)..httpClientAdapter = FakeHttpAdapter(
        status: 401, body: {'error': 'invalid or expired session'});
    await expectLater(dio.get('/decisions'), throwsA(isA<DioException>()));

    expect(signedIn.read(authControllerProvider).value, isNull);
  });
}
