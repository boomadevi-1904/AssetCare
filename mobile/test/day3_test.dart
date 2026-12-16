import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:assetcare/features/scanner/qr_parser.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:assetcare/features/preparation/preparation_provider.dart';
import 'package:assetcare/core/native/native_services.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/core/native/draft_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'helpers/fake_day2_apis.dart';

class FakeCamera extends CameraService {
  FakeCamera() : super(PermissionService());
  XFile? next;
  bool denied = false;
  @override
  Future<XFile?> capture() async {
    if (denied) throw const NativeFailure('Camera permission denied.');
    return next;
  }
}

class FakeLocation extends LocationService {
  FakeLocation() : super(PermissionService());
  bool fail = false;
  @override
  Future<Position> capture() async {
    if (fail) throw const NativeFailure('Location timed out.');
    return Position(
      latitude: 0,
      longitude: 0,
      timestamp: DateTime.utc(2000),
      accuracy: 1000,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

class FakeDraftStorage extends DraftStorage {
  @override
  Future<void> openScope(String owner, String scope) async {}
  @override
  Future<void> closeScope(String scope) => clear(scope);
  final removed = <String>[];
  int count = 0;
  @override
  Future<String> save(String userId, XFile source) async =>
      '/fake/$userId/${count++}.jpg';
  @override
  Future<void> remove(String userId, String path) async {
    removed.add(path);
  }

  @override
  Future<void> clear(String userId) async {
    removed.add(userId);
  }
}

class FakeBiometric extends BiometricService {
  bool result = false;
  @override
  Future<bool> authenticate() async => result;
}

void main() {
  test('QR parser accepts only bounded AssetCare V1 identities', () {
    expect(parseAssetQr('ASSETCARE:V1:AST-001'), 'AST-001');
    for (final value in [
      '',
      'https://example.invalid',
      'ASSETCARE:V2:AST-001',
      'ASSETCARE:V1:',
      'ASSETCARE:V1:../x',
      'ASSETCARE:V1:A:B',
      'ASSETCARE:V1:abc',
      'ASSETCARE:V1:${'A' * 65}',
    ]) {
      expect(() => parseAssetQr(value), throwsFormatException);
    }
  });
  test('biometric cancellation cannot unlock; success requires a valid server session', () async {
    final api = FakeAuthApi();
    final registrations = RegistrationStore();
    await registrations.write({'biometricEnabled': true});
    final auth = AuthProvider(
      api,
      MemoryTokenStore(),
      registrationStore: registrations,
    );
    final biometric = FakeBiometric();
    auth.biometrics = biometric;
    await auth.restoreSession();
    await auth.login('test@example.invalid', 'synthetic');
    auth.lock();
    expect(await auth.unlockBiometrics(), false);
    expect(auth.user, isNull);
    biometric.result = true;
    expect(await auth.unlockBiometrics(), true);
    auth.lock();
    api.profileFailure = const ApiFailure('Expired', status: 401);
    expect(await auth.unlockBiometrics(), false);
    expect(auth.user, isNull);
    expect(auth.accessToken, isNull);
    expect(await auth.unlockBiometrics(), false);
    auth.dispose();
  });
  test('registration memory store is isolated and clearable', () async {
    final one = RegistrationStore(), two = RegistrationStore();
    await one.write({'deviceId': 'fake'});
    expect(await two.read(), isNull);
    expect((await one.read())!['deviceId'], 'fake');
    await one.clear();
    expect(await one.read(), isNull);
  });
  test(
    'technician app lock hides user and preserves token; logout clears token',
    () async {
      final auth = AuthProvider(FakeAuthApi(), MemoryTokenStore());
      await auth.restoreSession();
      await auth.login('test@example.invalid', 'synthetic');
      auth.lock();
      expect(auth.status, AuthStatus.locked);
      expect(auth.user, isNull);
      expect(auth.accessToken, isNotNull);
      await auth.logout();
      expect(auth.status, AuthStatus.signedOut);
      expect(auth.accessToken, isNull);
      auth.dispose();
    },
  );
  test('preparation handles fake camera cancellation, denial, replacement and removal', () async {
    final camera = FakeCamera(), storage = FakeDraftStorage();
    final draft = PreparationProvider(
      'user-a',
      camera: camera,
      storage: storage,
    );
    await draft.capturePhoto();
    expect(draft.photoPath, isNull);
    camera.denied = true;
    await draft.capturePhoto();
    expect(draft.error, contains('denied'));
    camera.denied = false;
    camera.next = XFile.fromData(
      Uint8List.fromList([1, 2, 3]),
      name: 'synthetic.jpg',
    );
    await draft.capturePhoto();
    final old = draft.photoPath;
    expect(draft.photoSize, 3);
    await draft.capturePhoto();
    expect(draft.photoPath, isNot(old));
    expect(storage.removed, contains(old));
    await draft.removePhoto();
    expect(draft.photoPath, isNull);
    draft.dispose();
  });
  test(
    'fake GPS captures approximate accuracy and handles deadline failure',
    () async {
      final location = FakeLocation();
      final draft = PreparationProvider(
        'user-b',
        location: location,
        storage: FakeDraftStorage(),
      );
      await draft.captureLocation();
      expect(draft.position!.accuracy, 1000);
      location.fail = true;
      await draft.captureLocation();
      expect(draft.error, contains('timed out'));
      await draft.discard();
      expect(draft.position, isNull);
      draft.dispose();
    },
  );
}
