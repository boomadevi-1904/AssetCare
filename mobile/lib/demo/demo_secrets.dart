import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Only Android uses this persistent implementation. Desktop tests inject memory.
abstract class DemoSecrets {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class AndroidDemoSecrets implements DemoSecrets {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String _key(String key) => 'assetcare.demo.$key';
  @override
  Future<String?> read(String key) => _storage.read(key: _key(key));
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: _key(key), value: value);
  @override
  Future<void> remove(String key) => _storage.delete(key: _key(key));
}
