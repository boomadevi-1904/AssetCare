import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/features/auth/services/token_store.dart';

import 'revocation_test.dart' as fixtures;

String token(DateTime expires) {
  String encode(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  // Synthetic unsigned claims exercise only local expiry/binding UI policy.
  // No test token can authenticate with the backend.
  return '${encode({'typ': 'JWT'})}.${encode({'sub': fixtures.owner, 'did': 'synthetic-device', 'exp': expires.millisecondsSinceEpoch ~/ 1000})}.synthetic';
}

Future<AuthProvider> auth({
  Duration age = const Duration(minutes: 20),
  Duration expiry = const Duration(minutes: 20),
  bool biometrics = true,
  String? snapshotOwner,
}) async {
  final api = fixtures.DeviceApi()
    ..profileFailure = const ApiFailure('Offline');
  final registrations = RegistrationStore();
  await registrations.write({
    'userId': fixtures.owner,
    'deviceId': 'synthetic-device',
    'biometricEnabled': biometrics,
    'offlineProfile': {...api.profile.toJson(), 'id': ?snapshotOwner},
    'validatedAt': DateTime.now().subtract(age).toUtc().toIso8601String(),
  });
  final tokens = MemoryTokenStore();
  await tokens.write(token(DateTime.now().add(expiry)));
  final provider = AuthProvider(api, tokens, registrationStore: registrations)
    ..biometrics = fixtures.Gate();
  await provider.restoreSession();
  return provider;
}

void main() {
  test('previously validated unexpired technician session can unlock offline only after biometrics', () async {
    final provider = await auth();
    addTearDown(provider.dispose);
    expect(provider.status, AuthStatus.locked);
    expect(provider.user, isNull);
    expect(await provider.unlockBiometrics(), true);
    expect(provider.offlineMode, true);
    expect(provider.user!.id, fixtures.owner);
  });
  test('expired, stale, future-dated or foreign secure snapshots never grant offline access', () async {
    final providers = [
      await auth(expiry: const Duration(minutes: -1)),
      await auth(age: const Duration(hours: 5)),
      await auth(age: const Duration(minutes: -5)),
      await auth(snapshotOwner: 'other-owner'),
      await auth(biometrics: false),
    ];
    for (final provider in providers) {
      expect(provider.status, AuthStatus.restoreError);
      expect(provider.user, isNull);
      provider.dispose();
    }
  });
  test('biometric denial cannot expose cached records and logout cannot revive the saved session', () async {
    final provider = await auth();
    addTearDown(provider.dispose);
    (provider.biometrics as fixtures.Gate).available = false;
    expect(await provider.unlockBiometrics(), false);
    expect(provider.user, isNull);
    await provider.logout();
    expect(await provider.unlockBiometrics(), false);
    expect(provider.accessToken, isNull);
  });
}
