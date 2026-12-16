import 'package:image_picker/image_picker.dart';

import 'dart:typed_data';

class DraftStorage {
  Future<void> openScope(String owner, String scope) async {}
  Future<void> cleanupOwner(String owner) async {}
  Future<void> closeScope(String scope) async {}
  Future<String> save(String userId, XFile source) =>
      throw UnsupportedError('Android private storage required.');
  Future<Uint8List> read(String scope, String path) =>
      throw UnsupportedError('Android private storage required.');
  Future<void> remove(String userId, String path) async {}
  Future<void> clear(String userId) async {}
}
