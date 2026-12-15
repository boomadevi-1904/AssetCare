import 'package:dio/dio.dart';

import 'health_models.dart';

class HealthApiException implements Exception {
  const HealthApiException(this.message);
  final String message;
}

abstract class HealthApi {
  Future<HealthResponse> fetchHealth();
  Future<ReadinessResponse> fetchReadiness();
  void close() {}
}

class DioHealthApi extends HealthApi {
  DioHealthApi(this._dio);
  final Dio _dio;

  Future<Map<String, dynamic>> _get(
    String path, {
    bool readiness = false,
  }) async {
    try {
      final response = await _dio.get<Object?>(path);
      if (response.data is! Map<String, dynamic> ||
          (!readiness && response.statusCode != 200) ||
          (readiness &&
              response.statusCode != 200 &&
              response.statusCode != 503)) {
        throw const FormatException();
      }
      return response.data! as Map<String, dynamic>;
    } on DioException catch (error) {
      final timedOut = [
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
      ].contains(error.type);
      throw HealthApiException(
        timedOut ? 'The server took too long to respond. Please retry.' : 'Cannot reach AssetCare. Check the backend and your connection, then retry.',
      );
    } catch (_) {
      throw const HealthApiException(
        'The server returned an unexpected response. Please retry.',
      );
    }
  }

  @override
  Future<HealthResponse> fetchHealth() async {
    try {
      return HealthResponse.fromJson(await _get('/api/health'));
    } on FormatException {
      throw const HealthApiException(
        'The server returned an unexpected response. Please retry.',
      );
    }
  }

  @override
  Future<ReadinessResponse> fetchReadiness() async {
    try {
      return ReadinessResponse.fromJson(
        await _get('/api/health/ready', readiness: true),
      );
    } on FormatException {
      throw const HealthApiException(
        'The server returned an unexpected response. Please retry.',
      );
    }
  }

  @override
  void close() => _dio.close(force: true);
}
