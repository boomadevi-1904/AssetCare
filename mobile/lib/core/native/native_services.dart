import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:permission_handler/permission_handler.dart';

class NativeFailure implements Exception {
  const NativeFailure(this.message, {this.settings = false});
  final String message;
  final bool settings;
}

// Native activities and permission dialogs must not trigger background auth locking.
class NativeActivity {
  static int _depth = 0;
  static bool get busy => _depth > 0;
  static Future<T> run<T>(Future<T> Function() work) async {
    _depth++;
    try {
      return await work();
    } finally {
      _depth--;
    }
  }
}

class PermissionService {
  Future<void> camera() async => _request(
    Permission.camera,
    'Camera access is needed to scan assets or capture preparation photos.',
  );
  Future<void> location() async => _request(
    Permission.locationWhenInUse,
    'Foreground location is needed only for your requested capture.',
  );
  Future<void> _request(Permission permission, String reason) async {
    if (kIsWeb) throw const NativeFailure('Use Android for native capture.');
    await NativeActivity.run(() async {
      var status = await permission.status;
      if (status.isPermanentlyDenied || status.isRestricted) {
        throw NativeFailure(
          '$reason Enable permission in Settings.',
          settings: true,
        );
      }
      if (!status.isGranted) status = await permission.request();
      if (!status.isGranted) {
        throw NativeFailure(
          '$reason Permission denied.',
          settings: status.isPermanentlyDenied || status.isRestricted,
        );
      }
    });
  }

  Future<bool> settings() => NativeActivity.run(openAppSettings);
}

class BiometricService {
  final LocalAuthentication _auth = LocalAuthentication();
  Future<bool> authenticate() async {
    if (kIsWeb) return false;
    try {
      if (!await _auth.canCheckBiometrics ||
          (await _auth.getAvailableBiometrics()).isEmpty) {
        return false;
      }
      return await NativeActivity.run(
        () => _auth.authenticate(
          localizedReason: 'Unlock your existing AssetCare session',
          biometricOnly: true,
          persistAcrossBackgrounding: false,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}

class CameraService {
  CameraService(this.permissions, {this.ownerId});
  final String? ownerId;
  final _secure = const FlutterSecureStorage();
  static const _pending = 'assetcare.pending_camera_owner';
  final PermissionService permissions;
  final ImagePicker _picker = ImagePicker();
  Future<XFile?> capture() async {
    await permissions.camera();
    if (ownerId != null) await _secure.write(key: _pending, value: ownerId);
    try {
      return await NativeActivity.run(
        () => _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 80,
        ),
      );
    } catch (_) {
      throw const NativeFailure('Camera capture failed. Please retry.');
    }
  }

  Future<void> complete() async {
    if (ownerId != null && await _secure.read(key: _pending) == ownerId) {
      await _secure.delete(key: _pending);
    }
  }

  Future<List<XFile>> recover() async {
    if (kIsWeb || ownerId == null) return [];
    if (await _secure.read(key: _pending) != ownerId) return [];
    try {
      final result = await _picker.retrieveLostData();
      return result.files ?? [];
    } catch (_) {
      return [];
    }
  }
}

class LocationService {
  LocationService(this.permissions);
  final PermissionService permissions;
  Future<Position> capture() async {
    if (kIsWeb) {
      throw const NativeFailure('Use Android for foreground location capture.');
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const NativeFailure(
        'Location services are disabled. Enable them in Android Settings.',
        settings: true,
      );
    }
    await permissions.location();
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      ).timeout(const Duration(seconds: 18));
    } catch (_) {
      throw const NativeFailure(
        'Location could not be captured within the deadline. Retry outdoors; approximate location is supported.',
      );
    }
  }
}
