import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:assetcare/core/network/api_client.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/core/network/auth_interceptor.dart';

import 'revocation_test.dart' show DeviceApi, fixture;

class RevocationAdapter implements HttpClientAdapter {
  int status = 401;
  String? code = 'DEVICE_REVOKED';
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({
      'error': 'Untrusted internal detail must not reach UI',
      'code': code,
    }),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'gateway accepts only allowlisted revocation codes on HTTP 401',
    () async {
      final dio = createApiClient(), adapter = RevocationAdapter();
      dio.httpClientAdapter = adapter;
      final api = ApiGateway(dio);
      for (final code in [
        'DEVICE_REVOKED',
        'ACCOUNT_DISABLED',
        'REACTIVATION_REQUIRED',
      ]) {
        adapter.code = code;
        await expectLater(
          api.request('/api/auth/me'),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.requiresReactivation, 'terminal state', true)
                .having(
                  (e) => e.message.contains('internal detail'),
                  'sanitized',
                  false,
                ),
          ),
        );
      }
      adapter.status = 503;
      await expectLater(
        api.request('/api/auth/me'),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.requiresReactivation,
            'not terminal',
            false,
          ),
        ),
      );
      adapter.status = 401;
      adapter.code = 'UNKNOWN';
      await expectLater(
        api.request('/api/auth/me'),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.requiresReactivation,
            'not terminal',
            false,
          ),
        ),
      );
      dio.close();
    },
  );
  test('revoked protected response clears registration; an external-origin 401 does not', () async {
    final auth = await fixture(DeviceApi());
    await auth.technicianLogin('049273');
    final dio = createApiClient()..httpClientAdapter = RevocationAdapter();
    dio.interceptors.add(AuthInterceptor(auth, dio.options.baseUrl));
    await expectLater(
      dio.get<Object?>('https://external.example.invalid/path'),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);
    expect(auth.user, isNotNull);
    expect(auth.registration, isNotNull);
    await expectLater(
      dio.get<Object?>('/api/assets'),
      throwsA(isA<DioException>()),
    );
    await Future<void>.delayed(Duration.zero);
    expect(auth.user, isNull);
    expect(auth.registration, isNull);
    expect(auth.needsReactivation, true);
    dio.close();
    auth.dispose();
  });
}
