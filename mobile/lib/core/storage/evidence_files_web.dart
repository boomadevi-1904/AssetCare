import 'dart:typed_data';

class EvidenceFiles {
  EvidenceFiles(
    this.ownerId, {
    Object? directory,
    this.namespace = 'inspections',
  });
  final String ownerId;
  final String namespace;
  Future<String> save(String id, Uint8List bytes) async =>
      throw UnsupportedError('Persistent camera evidence requires Android.');
  Future<Uint8List> read(String id, String name) async =>
      throw UnsupportedError('Persistent camera evidence requires Android.');
  Future<void> remove(String id, List<String> names) async {}
}
