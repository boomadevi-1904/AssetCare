import 'dart:convert';
import 'dart:typed_data';

import 'package:assetcare/core/config/api_config.dart';
import 'package:assetcare/core/network/api_client.dart';
import 'package:assetcare/core/services/health_api.dart';
import 'package:assetcare/core/services/health_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class MockAdapter implements HttpClientAdapter {
  MockAdapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);
  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object body, int status) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  test(
    'Dio parses liveness and accepts 503 readiness as partial service status',
    () async {
      final dio = createApiClient()
        ..httpClientAdapter = MockAdapter((request) {
          if (request.path == '/api/health') {
            return jsonResponse({
              'status': 'ok',
              'service': 'AssetCare API',
            }, 200);
          }
          return jsonResponse({
            'status': 'not_ready',
            'services': {'database': 'connected', 'storage': 'timeout'},
          }, 503);
        });
      final api = DioHealthApi(dio);
      expect((await api.fetchHealth()).status, 'ok');
      final ready = await api.fetchReadiness();
      expect(ready.database, ServiceConnection.connected);
      expect(ready.storage, ServiceConnection.timeout);
      expect(ready.isReady, isFalse);
      api.close();
    },
  );

  test('Dio timeout and malformed responses produce safe messages', () async {
    final dio = createApiClient()
      ..httpClientAdapter = MockAdapter(
        (request) => throw DioException(
          requestOptions: request,
          type: DioExceptionType.connectionTimeout,
          message: 'private internal detail',
        ),
      );
    final api = DioHealthApi(dio);
    await expectLater(
      api.fetchHealth(),
      throwsA(
        isA<HealthApiException>().having(
          (e) => e.message,
          'message',
          contains('too long'),
        ),
      ),
    );
    dio.httpClientAdapter = MockAdapter(
      (_) => jsonResponse({'internal': 'unexpected details'}, 200),
    );
    await expectLater(api.fetchHealth(), throwsA(isA<HealthApiException>()));
    api.close();
  });

  test('invalid API URLs and inconsistent readiness models are rejected', () {
    expect(
      () => ApiConfig.validate('postgresql://localhost/db'),
      throwsFormatException,
    );
    expect(
      () => ApiConfig.validate('https://example.invalid?secret=value'),
      throwsFormatException,
    );
    expect(
      () => ReadinessResponse.fromJson({
        'status': 'ready',
        'services': {'database': 'unavailable', 'storage': 'connected'},
      }),
      throwsFormatException,
    );
  });
}
