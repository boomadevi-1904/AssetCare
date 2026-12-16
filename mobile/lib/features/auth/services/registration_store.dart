import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class RegistrationStore {
  RegistrationStore({this.persistent = false});
  final bool persistent;
  Map<String, dynamic>? _memory;
  static const _key = 'assetcare.registered_device';
  final _secure = const FlutterSecureStorage();
  Future<Map<String, dynamic>?> read() async {
    if (!persistent) return _memory;
    final value = await _secure.read(key: _key);
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> write(Map<String, dynamic> value) async {
    if (persistent) {
      await _secure.write(key: _key, value: jsonEncode(value));
    } else {
      _memory = Map.of(value);
    }
  }

  Future<void> clear() async {
    if (persistent) await _secure.delete(key: _key);
    _memory = null;
  }
}

RegistrationStore createRegistrationStore() =>
    RegistrationStore(persistent: !kIsWeb);
