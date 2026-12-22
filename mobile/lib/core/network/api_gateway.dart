import 'dart:typed_data';

import 'package:dio/dio.dart';

class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.status, this.code});
  final String? code;
  bool get requiresReactivation =>
      status == 401 &&
      const {
        'DEVICE_REVOKED',
        'ACCOUNT_DISABLED',
        'REACTIVATION_REQUIRED',
      }.contains(code);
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
        throw _failure(response.statusCode, response.data);
      }
      if (response.data is! Map<String, dynamic>) {
        throw const ApiFailure('The server returned an unexpected response.');
      }
      return response.data! as Map<String, dynamic>;
    } on DioException catch (error) {
      throw _failure(error.response?.statusCode, error.response?.data);
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw const ApiFailure('The server returned an unexpected response.');
    }
  }

  Future<Uint8List> readPhoto(String path) async {
    final response = await dio.get<List<int>>(
      path,
      options: Options(responseType: ResponseType.bytes),
    );
    if (response.statusCode != 200 || response.data == null) {
      throw const ApiFailure('Photo unavailable.');
    }
    return Uint8List.fromList(response.data!);
  }

  ApiFailure _failure(int? status, [Object? data]) {
    final candidate = data is Map ? data['code'] : null;
    final code =
        status == 401 &&
            const {
              'DEVICE_REVOKED',
              'ACCOUNT_DISABLED',
              'REACTIVATION_REQUIRED',
            }.contains(candidate)
        ? candidate as String
        : null;
    if (code != null) {
      return ApiFailure(
        'Device access ended. Contact ADMIN for a new activation code.',
        status: status,
        code: code,
      );
    }
    return ApiFailure(switch (status) {
      400 => 'Check the entered values and try again.',
      401 => 'Your session is invalid or expired. Please sign in.',
      403 => 'You do not have permission to do this.',
      404 => 'The requested record is unavailable.',
      409 => 'A unique value already exists or the account requires an update.',
      423 => 'Account temporarily locked. Try later or contact ADMIN.',
      429 => 'Too many login attempts. Please try again later.',
      503 => 'The service is temporarily unavailable. Please retry.',
      _ => 'Cannot reach AssetCare. Check your connection and retry.',
    }, status: status);
  }
}
