import 'package:dio/dio.dart';

import '../config/api_config.dart';

Dio createApiClient() {
  return Dio(
    BaseOptions(
      baseUrl: ApiConfig.validate(ApiConfig.configuredBaseUrl),
      connectTimeout: const Duration(seconds: 3),
      sendTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
      responseType: ResponseType.json,
      followRedirects: false,
      // Readiness deliberately uses 503 for a valid partial-failure response.
      validateStatus: (status) =>
          status != null && ((status >= 200 && status < 300) || status == 503),
    ),
  );
}
