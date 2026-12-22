import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/native/draft_storage.dart';
import '../../core/native/native_services.dart';
import '../assets/models/asset.dart';
import '../../core/database/local_record.dart';

class PreparationProvider extends ChangeNotifier {
  PreparationProvider(
    this.userId, {
    CameraService? camera,
    LocationService? location,
    DraftStorage? storage,
    bool recoverOnStart = true,
  }) : camera = camera ?? CameraService(PermissionService(), ownerId: userId),
       location = location ?? LocationService(PermissionService()),
       storage = storage ?? DraftStorage() {
    _ready = this.storage.openScope(userId, _scope);
    // Initialization failure is surfaced by the next operation rather than leaked.
    unawaited(_ready.catchError((Object _) {}));
    if (recoverOnStart) {
      scheduleMicrotask(() {
        if (!_disposed) unawaited(recover());
      });
    }
  }
  final String userId;
  late final String _scope =
      '$userId-${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  late final Future<void> _ready;
  final CameraService camera;
  final LocationService location;
  final DraftStorage storage;
  Asset? asset;
  LocalInspection? inspection;
  String? photoPath, originalFilename, mimeType, error;
  DateTime? capturedAt;
  int? photoSize;
  Position? position;
  bool busy = false, _disposed = false;
  bool get hasDraft => asset != null || photoPath != null || position != null;
  void select(Asset value) {
    if (asset?.id != value.id) inspection = null;
    asset = value;
    notifyListeners();
  }

  Future<void> capturePhoto() => _work(() async {
    final file = await camera.capture();
    if (file != null) await _keep(file);
    await camera.complete();
  });
  Future<void> recover() => _work(() async {
    final files = await camera.recover();
    if (files.isNotEmpty) await _keep(files.first);
    await camera.complete();
  });
  Future<void> _keep(XFile file) async {
    if (_disposed) return;
    final path = await storage.save(_scope, file);
    if (_disposed) {
      await storage.remove(_scope, path);
      return;
    }
    final previous = photoPath;
    photoPath = path;
    originalFilename = file.name;
    photoSize = await file.length();
    capturedAt = DateTime.now();
    mimeType = path.endsWith('.png') ? 'image/png' : 'image/jpeg';
    if (previous != null) await storage.remove(_scope, previous);
  }

  Future<Uint8List> readPhoto() async {
    await _ready;
    if (_disposed || photoPath == null) {
      throw StateError('No active draft photo.');
    }
    return storage.read(_scope, photoPath!);
  }

  Future<void> removePhoto() => _work(() async {
    final path = photoPath;
    if (path != null) await storage.remove(_scope, path);
    photoPath = null;
    capturedAt = null;
    originalFilename = null;
    photoSize = null;
    mimeType = null;
  });
  Future<void> captureLocation() => _work(() async {
    final result = await location.capture();
    if (!_disposed) position = result;
  });
  Future<void> _work(Future<void> Function() action) async {
    if (_disposed || busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _ready;
      if (!_disposed) await action();
    } catch (e) {
      error = e is NativeFailure ? e.message : 'Capture or private file storage failed. Retry or open Android Settings.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> discard() => _work(() async {
    await storage.clear(_scope);
    if (_disposed) return;
    asset = null;
    inspection = null;
    photoPath = null;
    position = null;
    originalFilename = null;
    mimeType = null;
    photoSize = null;
    capturedAt = null;
  });

  @override
  void dispose() {
    _disposed = true;
    unawaited(
      _ready.then((_) => storage.closeScope(_scope)).catchError((Object _) {}),
    );
    super.dispose();
  }
}
