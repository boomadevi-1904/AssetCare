import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/core/native/native_services.dart';
import 'package:assetcare/features/auth/models/app_user.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/features/auth/services/token_store.dart';

import 'helpers/fake_day2_apis.dart';

const owner = '11111111-1111-4111-8111-111111111111';

class DeviceApi extends FakeAuthApi {
  DeviceApi() {
    profile = const AppUser(
      id: owner,
      name: 'Test Technician',
      email: '',
      role: UserRole.technician,
      deviceId: 'synthetic-device',
    );
  }
  ApiFailure? pinFailure, deregisterFailure;
  Completer<AppUser>? pendingProfile;
  Completer<Map<String, dynamic>>? pendingSetup;
  bool failLogout = false;
  ApiFailure? logoutFailure;
  @override
  Future<AppUser> me() => pendingProfile?.future ?? super.me();
  @override
  Future<void> logout() async {
    if (logoutFailure != null) throw logoutFailure!;
    if (failLogout) throw const ApiFailure('Offline');
  }

  @override
  Future<void> deregister() async {
    if (deregisterFailure != null) throw deregisterFailure!;
  }

  @override
  Future<Map<String, dynamic>> technician(
    String action,
    Map<String, dynamic> body,
  ) async {
    if (action == 'set-pin' && pendingSetup != null) {
      return pendingSetup!.future;
    }
    if (pinFailure != null) throw pinFailure!;
    return {
      'accessToken': 'synthetic-session',
      'user': {
        'id': owner,
        'name': 'Test',
        'email': null,
        'role': 'TECHNICIAN',
      },
    };
  }
}

class Gate extends BiometricService {
  bool available = true;
  Completer<bool>? pending;
  @override
  Future<bool> authenticate() async => pending?.future ?? available;
}

class RetryRegistrationStore extends RegistrationStore {
  bool failClear = true;
  @override
  Future<void> clear() async {
    if (failClear) throw StateError('Synthetic secure deletion failure');
    await super.clear();
  }
}

Future<AuthProvider> fixture(
  DeviceApi api, {
  RegistrationStore? registration,
  TokenStore? tokens,
  Future<void> Function(String)? cleanup,
}) async {
  registration ??= RegistrationStore();
  tokens ??= MemoryTokenStore();
  await registration.write({
    'userId': owner,
    'phoneNumber': '+15555550123',
    'deviceId': 'synthetic-device',
    'deviceCredential': 'synthetic-secret',
    'biometricEnabled': true,
  });
  final auth = AuthProvider(
    api,
    tokens,
    registrationStore: registration,
    clearUserData: cleanup,
  );
  await auth.restoreSession();
  return auth;
}

void main() {
  test('a terminal revocation received during logout still removes device credentials', () async {
    final api = DeviceApi();
    final auth = await fixture(api);
    await auth.technicianLogin('049273');
    api.logoutFailure = const ApiFailure(
      'Revoked',
      status: 401,
      code: 'DEVICE_REVOKED',
    );
    await auth.logout();
    expect(auth.registration, isNull);
    expect(auth.needsReactivation, true);
    expect(auth.accessToken, isNull);
    auth.dispose();
  });
  test('removing registration cannot bypass restoration lock on a valid technician session', () async {
    final token = MemoryTokenStore();
    await token.write('synthetic-session');
    final auth = AuthProvider(DeviceApi(), token);
    await auth.restoreSession();
    expect(auth.user, isNull);
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.needsReactivation, true);
    expect(await token.read(), isNull);
    expect(await auth.unlockBiometrics(), false);
    auth.dispose();
  });
  test('registered technician restoration stays locked regardless of biometric preference', () async {
    final token = MemoryTokenStore();
    await token.write('synthetic-session');
    final auth = await fixture(DeviceApi(), tokens: token);
    expect(auth.status, AuthStatus.locked);
    expect(auth.user, isNull);
    expect(auth.accessToken, isNotNull);
    auth.dispose();
  });
  test('confirmed PIN device revocation clears credentials, biometric preference, token and owned cache', () async {
    final api = DeviceApi()
      ..pinFailure = const ApiFailure(
        'Revoked',
        status: 401,
        code: 'DEVICE_REVOKED',
      );
    final removed = <String>[];
    final auth = await fixture(
      api,
      cleanup: (id) async {
        removed.add(id);
      },
    );
    expect(await auth.technicianLogin('049273'), false);
    expect(auth.registration, isNull);
    expect(auth.biometricEnabled, false);
    expect(auth.accessToken, isNull);
    expect(await auth.registrations.read(), isNull);
    expect(auth.needsReactivation, true);
    expect(removed, [owner]);
    auth.dispose();
  });
  test('network error and incorrect PIN preserve device registration and preferences', () async {
    final api = DeviceApi(), auth = await fixture(api);
    for (final failure in [
      const ApiFailure('Offline'),
      const ApiFailure('Wrong PIN', status: 401),
    ]) {
      api.pinFailure = failure;
      expect(await auth.technicianLogin('049273'), false);
      expect(auth.registration, isNotNull);
      expect(auth.biometricEnabled, true);
      expect(auth.needsReactivation, false);
    }
    auth.dispose();
  });
  test('protected request revocation uses generation guard and cannot clear a newer session', () async {
    final auth = await fixture(DeviceApi());
    await auth.technicianLogin('049273');
    final generation = auth.generation;
    await auth.rejectSession(generation, code: 'DEVICE_REVOKED');
    expect(auth.user, isNull);
    expect(auth.needsReactivation, true);
    await auth.login('admin@example.invalid', 'synthetic');
    await auth.rejectSession(generation, code: 'DEVICE_REVOKED');
    expect(auth.user, isNotNull);
    auth.dispose();
  });
  test(
    'failed secure removal blocks reactivation until retry succeeds',
    () async {
      final registrations = RetryRegistrationStore();
      final auth = await fixture(DeviceApi(), registration: registrations);
      await auth.removeLocalRegistration(confirmed: true);
      expect(auth.status, AuthStatus.restoreError);
      expect(auth.accessToken, isNull);
      expect(auth.biometricEnabled, false);
      expect(await auth.technicianLogin('049273'), false);
      await auth.restoreSession();
      expect(auth.status, AuthStatus.restoreError);
      registrations.failClear = false;
      await auth.recover();
      expect(auth.status, AuthStatus.signedOut);
      expect(await registrations.read(), isNull);
      auth.dispose();
    },
  );
  test('offline deregistration preserves registration; confirmed deregistration removes it', () async {
    final api = DeviceApi(), auth = await fixture(api);
    await auth.technicianLogin('049273');
    api.deregisterFailure = const ApiFailure('Offline');
    expect(await auth.deregister(), false);
    expect(auth.registration, isNotNull);
    expect(auth.message, contains('not confirmed'));
    api.deregisterFailure = null;
    expect(await auth.deregister(), true);
    expect(auth.registration, isNull);
    expect(auth.user, isNull);
    auth.dispose();
  });
  test('logout retains device but never lets biometrics restore the revoked session', () async {
    final auth = await fixture(DeviceApi());
    auth.biometrics = Gate();
    await auth.technicianLogin('049273');
    await auth.logout();
    expect(auth.registration, isNotNull);
    expect(auth.accessToken, isNull);
    expect(await auth.unlockBiometrics(), false);
    auth.dispose();
  });
  test(
    'stale biometric validation failure cannot sign out a newer login',
    () async {
      final api = DeviceApi(), auth = await fixture(api);
      auth.biometrics = Gate();
      await auth.technicianLogin('049273');
      auth.lock();
      api.pendingProfile = Completer<AppUser>();
      final unlock = auth.unlockBiometrics();
      await Future<void>.delayed(Duration.zero);
      await auth.logout();
      await auth.login('admin@example.invalid', 'synthetic');
      api.pendingProfile!.completeError(
        const ApiFailure('Expired', status: 401),
      );
      expect(await unlock, false);
      expect(auth.user, isNotNull);
      auth.dispose();
    },
  );
  test('biometric enrollment finishing after logout cannot restore an obsolete preference', () async {
    final auth = await fixture(DeviceApi());
    await auth.technicianLogin('049273');
    final gate = Gate()..pending = Completer<bool>();
    auth.biometrics = gate;
    final enroll = auth.enableBiometrics(true);
    await auth.removeLocalRegistration(confirmed: true);
    gate.pending!.complete(true);
    expect(await enroll, false);
    expect(auth.registration, isNull);
    expect(await auth.registrations.read(), isNull);
    auth.dispose();
  });
  test(
    'late PIN setup after local removal cannot restore a device or token',
    () async {
      final api = DeviceApi()..pendingSetup = Completer<Map<String, dynamic>>();
      final auth = await fixture(api);
      final setup = auth.setPin(
        '+15555550123',
        'synthetic-grant',
        '049273',
        '049273',
      );
      await auth.removeLocalRegistration();
      api.pendingSetup!.complete({
        'accessToken': 'synthetic-session',
        'user': {
          'id': owner,
          'name': 'Test',
          'email': null,
          'role': 'TECHNICIAN',
        },
        'device': {'id': 'synthetic-device'},
        'deviceCredential': 'synthetic-secret',
      });
      expect(await setup, false);
      expect(await auth.registrations.read(), isNull);
      expect(auth.accessToken, isNull);
      auth.dispose();
    },
  );
}
