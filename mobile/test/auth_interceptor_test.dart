import 'dart:typed_data';

import 'package:assetcare/core/network/api_client.dart';
import 'package:assetcare/core/network/auth_interceptor.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_day2_apis.dart';

class CaptureAdapter implements HttpClientAdapter {
  bool attached = false;
  int status = 200;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    attached = options.headers.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    return ResponseBody.fromString(
      '{}',
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('bearer tokens stay on configured backend; a current 401 clears the session', () async {
    final store = MemoryTokenStore();
    final auth = AuthProvider(FakeAuthApi(), store);
    await auth.restoreSession();
    await auth.login('test@example.invalid', 'synthetic-test-password');
    final capture = CaptureAdapter();
    final dio = createApiClient()..httpClientAdapter = capture;
    dio.interceptors.add(AuthInterceptor(auth, dio.options.baseUrl));
    await dio.get<Object?>('/api/assets');
    expect(capture.attached, true);
    await dio.get<Object?>('https://external.example.invalid/path');
    expect(capture.attached, false);
    capture.status = 401;
    await expectLater(
      dio.get<Object?>('https://external.example.invalid/path'),
      throwsA(isA<DioException>()),
    );
    expect(auth.status, AuthStatus.authenticated);
    await expectLater(
      dio.get<Object?>('/api/assets'),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);
    expect(auth.status, AuthStatus.signedOut);
    expect(await store.read(), isNull);
    dio.close();
    auth.dispose();
  });
}
