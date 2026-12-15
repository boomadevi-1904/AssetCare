import 'dart:async';

import 'package:dio/dio.dart';

import '../../features/auth/providers/auth_provider.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.auth, String baseUrl) : backend = Uri.parse(baseUrl);
  final AuthProvider auth;
  final Uri backend;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra.remove('authGeneration');
    options.headers.removeWhere(
      (key, _) => key.toLowerCase() == 'authorization',
    );
    final uri = options.uri;
    final path = backend.path.replaceFirst(RegExp(r'/+$'), '');
    final sameBackend =
        uri.origin == backend.origin &&
        (path.isEmpty || uri.path.startsWith('$path/'));
    if (sameBackend &&
        !uri.path.endsWith('/api/auth/login') &&
        auth.accessToken != null) {
      options.headers['Authorization'] = 'Bearer ${auth.accessToken}';
      options.extra['authGeneration'] = auth.generation;
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final generation = err.requestOptions.extra['authGeneration'];
    if (err.response?.statusCode == 401 && generation is int) {
      unawaited(auth.expireIfCurrent(generation));
    }
    handler.next(err);
  }
}
