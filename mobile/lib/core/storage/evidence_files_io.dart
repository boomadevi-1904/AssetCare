import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../database/local_record.dart';

// A separate tree from transient preparation: Day 3 cleanup cannot erase queued evidence.
class EvidenceFiles {
  EvidenceFiles(this.ownerId, {this.directory, this.namespace = 'inspections'});
  final String ownerId;
  final String namespace;
  final Future<Directory> Function()? directory;
  static final _uuid = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
  );
  Future<Directory> _folder(String id) async {
    if (!const {'inspections', 'demo-inspections'}.contains(namespace) ||
        !_uuid.hasMatch(ownerId) ||
        !_uuid.hasMatch(id)) {
      throw const FileSystemException('Invalid evidence owner.');
    }
    final base = await (directory ?? getApplicationSupportDirectory)();
    await base.create(recursive: true);
    var current = Directory(await base.resolveSymbolicLinks());
    for (final part in [namespace, ownerId, id]) {
      current = Directory('${current.path}/$part');
      final type = await FileSystemEntity.type(
        current.path,
        followLinks: false,
      );
      if (type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.directory) {
        throw const FileSystemException('Unsafe evidence directory.');
      }
      await current.create();
    }
    return current;
  }

  Future<File> _file(String id, String name) async {
    if (!RegExp(r'^[a-f0-9-]{36}\.(jpg|png)$').hasMatch(name)) {
      throw const FileSystemException('Invalid evidence reference.');
    }
    final file = File('${(await _folder(id)).path}/$name');
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw const FileSystemException('Unsafe evidence file.');
    }
    return file;
  }

  Future<String> save(String id, Uint8List bytes) async {
    if (bytes.length < 8 || bytes.length > 8 * 1024 * 1024) {
      throw const FileSystemException('Photo must fit within 8 MiB.');
    }
    final png = bytes[0] == 137 && bytes[1] == 80 && bytes[2] == 78;
    final jpeg = bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255;
    if (!png && !jpeg) {
      throw const FileSystemException('Use a JPEG or PNG photo.');
    }
    final name = '${newSubmissionId()}.${png ? 'png' : 'jpg'}';
    final file = await _file(id, name);
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
    return name;
  }

  Future<Uint8List> read(String id, String name) async {
    final file = await _file(id, name);
    final size = await file.length();
    if (size < 8 || size > 8 * 1024 * 1024) {
      throw const FileSystemException('Evidence is missing or invalid.');
    }
    return file.readAsBytes();
  }

  Future<void> remove(String id, List<String> names) async {
    // Explicit references only. Unknown files, symlinks and other owners are preserved.
    for (final name in names) {
      final file = await _file(id, name);
      if (await file.exists()) await file.delete();
    }
  }
}
