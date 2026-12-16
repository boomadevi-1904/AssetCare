import '../../../core/network/api_gateway.dart';
import '../models/app_user.dart';

abstract class AuthApi {
  Future<AuthResult> login(String email, String password);
  Future<AppUser> me();
  Future<void> logout() async {}
  Future<Map<String, dynamic>> technician(
    String action,
    Map<String, dynamic> body,
  ) => throw const ApiFailure('Technician service unavailable.');
  Future<void> deregister() =>
      throw const ApiFailure('Device service unavailable.');
}

class DioAuthApi extends AuthApi {
  DioAuthApi(this.client);
  final ApiGateway client;
  @override
  Future<AuthResult> login(String email, String password) async {
    try {
      return AuthResult.fromJson(
        await client.request(
          '/api/auth/login',
          method: 'POST',
          body: {'email': email.trim().toLowerCase(), 'password': password},
        ),
      );
    } on ApiFailure catch (error) {
      if (error.status == 401) {
        throw const ApiFailure('Invalid email or password.', status: 401);
      }
      rethrow;
    } on FormatException {
      throw const ApiFailure('Unexpected login response. Please retry.');
    }
  }

  @override
  Future<void> logout() async {
    await client.request('/api/auth/logout', method: 'POST');
  }

  @override
  Future<Map<String, dynamic>> technician(
    String action,
    Map<String, dynamic> body,
  ) => client.request(
    '/api/auth/technician/$action',
    method: 'POST',
    body: body,
  );
  @override
  Future<void> deregister() async {
    await client.request('/api/auth/technician/deregister', method: 'POST');
  }

  @override
  Future<AppUser> me() async {
    try {
      final json = await client.request('/api/auth/me');
      return AppUser.fromJson(json['user'] as Map<String, dynamic>);
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw const ApiFailure('Unexpected profile response. Please retry.');
    }
  }
}
