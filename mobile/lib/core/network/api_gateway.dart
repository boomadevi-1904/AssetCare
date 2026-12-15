import 'package:dio/dio.dart';

class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.status});
  final String message;
  final int? status;
}

class ApiGateway {
  ApiGateway(this.dio);
  final Dio dio;

  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method),
      );
      if (response.statusCode == null || response.statusCode! >= 300) {
        throw _failure(response.statusCode);
      }
      if (response.data is! Map<String, dynamic>) {
        throw const ApiFailure('The server returned an unexpected response.');
      }
      return response.data! as Map<String, dynamic>;
    } on DioException catch (error) {
      throw _failure(error.response?.statusCode);
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw const ApiFailure('The server returned an unexpected response.');
    }
  }

  ApiFailure _failure(int? status) => ApiFailure(switch (status) {
    400 => 'Check the entered values and try again.',
    401 => 'Your session is invalid or expired. Please sign in.',
    403 => 'You do not have permission to do this.',
    404 => 'The requested asset is unavailable.',
    409 => 'That asset code already exists.',
    429 => 'Too many login attempts. Please try again later.',
    503 => 'The service is temporarily unavailable. Please retry.',
    _ => 'Cannot reach AssetCare. Check your connection and retry.',
  }, status: status);
}
