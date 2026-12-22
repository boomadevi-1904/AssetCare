import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/database/local_record.dart';
import '../../core/network/api_gateway.dart';

abstract class InspectionTransport {
  Future<void> authorize();
  Future<Map<String, dynamic>?> reconcile(String id);
  Future<Map<String, dynamic>> submit(
    LocalInspection record,
    List<Uint8List> photos,
  );
}

class DioInspectionTransport implements InspectionTransport {
  DioInspectionTransport(this.api);
  final ApiGateway api;
  @override
  Future<void> authorize() async {
    await api.request('/api/auth/me');
    final ready = await api.request('/api/health/ready');
    if (ready['status'] != 'ready') {
      throw const ApiFailure(
        'Backend dependencies are unavailable.',
        status: 503,
      );
    }
  }

  @override
  Future<Map<String, dynamic>?> reconcile(String id) async {
    try {
      return (await api.request('/api/inspections/client/$id'))['inspection']
          as Map<String, dynamic>;
    } on ApiFailure catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  @override
  Future<Map<String, dynamic>> submit(
    LocalInspection record,
    List<Uint8List> photos,
  ) async {
    final form = FormData();
    form.fields.add(MapEntry('metadata', jsonEncode(record.payload)));
    for (var i = 0; i < photos.length; i++) {
      final png = record.photos[i].endsWith('.png');
      form.files.add(
        MapEntry(
          'photos',
          MultipartFile.fromBytes(
            photos[i],
            filename: png ? 'evidence.png' : 'evidence.jpg',
            contentType: DioMediaType('image', png ? 'png' : 'jpeg'),
          ),
        ),
      );
    }
    try {
      final response = await api.dio.post<Map<String, dynamic>>(
        '/api/inspections',
        data: form,
        options: Options(
          sendTimeout: const Duration(seconds: 45),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      if (response.statusCode == null || response.statusCode! >= 300) {
        throw ApiFailure(
          'Submission failed. Reconcile before retrying.',
          status: response.statusCode,
        );
      }
      return response.data!['inspection'] as Map<String, dynamic>;
    } on DioException catch (e) {
      final body = e.response?.data;
      throw ApiFailure(
        'Submission could not be confirmed. Your evidence is retained.',
        status: e.response?.statusCode,
        code:
            e.response?.statusCode == 409 &&
                body is Map &&
                body['code'] == 'ASSET_INACTIVE'
            ? 'ASSET_INACTIVE'
            : null,
      );
    }
  }
}
