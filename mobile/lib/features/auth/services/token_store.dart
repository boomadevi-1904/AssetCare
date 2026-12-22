import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class MemoryTokenStore extends TokenStore {
  String? _token;
  @override
  Future<String?> read() async => _token;
  @override
  Future<void> write(String token) async {
    _token = token;
  }

  @override
  Future<void> clear() async {
    _token = null;
  }
}

class SecureTokenStore extends TokenStore {
  SecureTokenStore({this.key = 'assetcare.access_token'});
  final String key;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: key);
  @override
  Future<void> write(String token) => _storage.write(key: key, value: token);
  @override
  Future<void> clear() => _storage.delete(key: key);
}

// Browsers deliberately have no persistent session storage, even encrypted localStorage.
TokenStore createTokenStore() =>
    kIsWeb ? MemoryTokenStore() : SecureTokenStore();
