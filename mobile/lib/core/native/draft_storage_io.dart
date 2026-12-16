import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

// Scope leases last for this process only. Drafts are intentionally memory-only:
// after process death an unleased scope is abandoned, not a restorable draft.
class DraftStorage {
  DraftStorage({Future<Directory> Function()? supportDirectory})
    : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _supportDirectory;
  static final Map<String, Map<String, DraftStorage>> _active = {};
  static Future<void> _queue = Future.value();
  final Map<String, String> _owners = {};
  static final _ownerPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final _photoPattern = RegExp(r'^[0-9a-f]{32}\.(jpg|png)(\.part)?$');

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _queue.catchError((Object _) {}).then((_) => work());
    _queue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace stack) {},
    );
    return result;
  }

  Future<Directory> _root() async {
    final support = await _supportDirectory();
    await support.create(recursive: true);
    final root = Directory(
      '${await support.resolveSymbolicLinks()}/preparation',
    );
    final type = await FileSystemEntity.type(root.path, followLinks: false);
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.notFound &&
            type != FileSystemEntityType.directory)) {
      throw const FileSystemException('Unsafe draft directory.');
    }
    await root.create();
    return root;
  }

  bool _belongsTo(String owner, String scope) =>
      _ownerPattern.hasMatch(owner) &&
      scope.startsWith('$owner-') &&
      RegExp(r'^[0-9a-f]{1,32}$').hasMatch(scope.substring(owner.length + 1));

  Future<void> openScope(String owner, String scope) => _serial(() async {
    if (!_belongsTo(owner, scope)) {
      throw const FileSystemException('Invalid draft owner.');
    }
    final root = await _root();
    final active = _active.putIfAbsent(root.path, () => {});
    if (active.containsKey(scope) && active[scope] != this) {
      throw const FileSystemException('Draft scope is already in use.');
    }
    _owners[scope] = owner;
    active[scope] = this; // Reserve before cleanup or any asynchronous capture.
    try {
      await _cleanOwner(root, owner);
    } catch (_) {
      _owners.remove(scope);
      active.remove(scope);
      rethrow;
    }
  });

  // Only this authenticated owner's recognizable, unleased scopes are eligible.
  Future<void> cleanupOwner(String owner) => _serial(() async {
    if (!_ownerPattern.hasMatch(owner)) {
      throw const FileSystemException('Invalid draft owner.');
    }
    await _cleanOwner(await _root(), owner);
  });

  Future<void> _cleanOwner(Directory root, String owner) async {
    await for (final entry in root.list(followLinks: false)) {
      final scope = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (entry is Directory &&
          _belongsTo(owner, scope) &&
          !(_active[root.path]?.containsKey(scope) ?? false)) {
        await _deletePhotos(entry);
      }
    }
  }

  // Never follow links, recursively traverse unknown files, or delete foreign data.
  Future<void> _deletePhotos(Directory directory) async {
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is File &&
          _photoPattern.hasMatch(entry.uri.pathSegments.last)) {
        await entry.delete();
      }
    }
    if (await directory.list(followLinks: false).isEmpty) {
      await directory.delete();
    }
  }

  Future<Directory> _leasedDirectory(String scope) async {
    final owner = _owners[scope];
    final root = await _root();
    if (owner == null ||
        !_belongsTo(owner, scope) ||
        _active[root.path]?[scope] != this) {
      throw const FileSystemException('Inactive draft scope.');
    }
    final directory = Directory('${root.path}/$scope');
    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.notFound &&
            type != FileSystemEntityType.directory)) {
      throw const FileSystemException('Unsafe draft scope.');
    }
    return directory;
  }

  Future<String> save(String scope, XFile source) => _serial(() async {
    final directory = await _leasedDirectory(scope);
    final length = await source.length();
    if (length < 4 || length > 8 * 1024 * 1024) {
      throw const FileSystemException('Photo must be smaller than 8 MiB.');
    }
    final bytes = await source.readAsBytes();
    if (bytes.length != length) {
      throw const FileSystemException('Photo changed during capture.');
    }
    final jpeg = bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255;
    const pngHeader = [137, 80, 78, 71, 13, 10, 26, 10];
    final png =
        bytes.length >= 8 &&
        List.generate(8, (i) => bytes[i] == pngHeader[i]).every((v) => v);
    if (!jpeg && !png) {
      throw const FileSystemException('Unsupported image format.');
    }
    await directory.create();
    final random = Random.secure();
    final name = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final target = File('${directory.path}/$name.${jpeg ? 'jpg' : 'png'}');
    final pending = File('${target.path}.part');
    await pending.writeAsBytes(bytes, flush: true);
    await pending.rename(
      target.path,
    ); // Interrupted writes remain recognizable orphans.
    return target.path;
  });

  Future<Uint8List> read(String scope, String path) => _serial(() async {
    final directory = await _leasedDirectory(scope);
    final file = File(path);
    if (file.parent.path != directory.path ||
        !_photoPattern.hasMatch(file.uri.pathSegments.last) ||
        await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        await file.length() > 8 * 1024 * 1024) {
      throw const FileSystemException('Photo is outside this draft.');
    }
    return file.readAsBytes();
  });

  Future<void> remove(String scope, String path) => _serial(() async {
    if (!_owners.containsKey(scope)) return;
    final directory = await _leasedDirectory(scope);
    final file = File(path);
    if (file.parent.path != directory.path ||
        !_photoPattern.hasMatch(file.uri.pathSegments.last)) {
      return;
    }
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await file.delete();
    }
  });

  Future<void> clear(String scope) => _serial(() async {
    if (!_owners.containsKey(scope)) return;
    await _deletePhotos(await _leasedDirectory(scope));
  });

  Future<void> closeScope(String scope) => _serial(() async {
    if (!_owners.containsKey(scope)) return;
    final root = await _root();
    try {
      await _deletePhotos(await _leasedDirectory(scope));
    } finally {
      _owners.remove(scope);
      _active[root.path]?.remove(scope);
    }
  });
}
