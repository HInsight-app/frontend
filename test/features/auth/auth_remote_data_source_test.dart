import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hinsight/core.dart';
import 'package:hinsight/src/features/auth/auth.dart';

import '../../helpers/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter server;
  late AuthRemoteDataSourceImpl auth;

  setUp(() {
    server = FakeHttpAdapter();
    auth = AuthRemoteDataSourceImpl(
        dio: Dio(BaseOptions(baseUrl: 'https://api.test'))
          ..httpClientAdapter = server);
  });

  test('login and register read the session', () async {
    server.body = {
      'token': 't-1',
      'user': {'id': 'u1', 'email': 'a@b.test', 'display_name': 'Ana'},
    };

    expect((await auth.login('a@b.test', 'pw', true)).token, 't-1');
    expect((await auth.register('Ana', 'a@b.test', 'pw', true)).user.id, 'u1');
  });

  test("a reply that isn't the backend's is a clear error", () async {
    final unreadable = throwsA(isA<ApiException>()
        .having((e) => e.message, 'message', contains('could not read')));

    for (final body in ['<html>Log in to Wi-Fi</html>', '', null, const {}]) {
      server.body = body;
      await expectLater(auth.login('a@b.test', 'pw', true), unreadable,
          reason: '$body');
      await expectLater(auth.register('Ana', 'a@b.test', 'pw', true), unreadable,
          reason: '$body');
    }
  });
}
