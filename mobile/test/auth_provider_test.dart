import 'dart:async';

import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/features/auth/models/app_user.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_day2_apis.dart';

class FailingClearStore extends MemoryTokenStore {
  bool fail = true;
  @override
  Future<void> clear() async {
    if (fail) throw StateError('Synthetic storage failure');
    await super.clear();
  }
}

void main() {
  test('failed secure deletion clears UI state and blocks sign-in until removal succeeds', () async {
    final store = FailingClearStore();
    final auth = AuthProvider(FakeAuthApi(role: UserRole.admin), store);
    await auth.restoreSession();
    await auth.login('test@example.invalid', 'synthetic-test-password');
    await auth.logout();
    expect(auth.user, isNull);
    expect(auth.accessToken, isNull);
    expect(auth.status, AuthStatus.restoreError);
    expect(
      await auth.login('test@example.invalid', 'synthetic-test-password'),
      false,
    );
    store.fail = false;
    await auth.recover();
    expect(auth.status, AuthStatus.signedOut);
    expect(await store.read(), isNull);
    auth.dispose();
  });
  test(
    'login stores only token, restores profile and logout clears session',
    () async {
      final api = FakeAuthApi(role: UserRole.admin);
      final store = MemoryTokenStore();
      final auth = AuthProvider(api, store);
      await auth.restoreSession();
      expect(auth.status, AuthStatus.signedOut);
      expect(
        await auth.login('test@example.invalid', 'synthetic-test-password'),
        true,
      );
      expect(await store.read(), isNotNull);
      expect(auth.user!.role, UserRole.admin);
      final restored = AuthProvider(api, store);
      await restored.restoreSession();
      expect(restored.status, AuthStatus.authenticated);
      await restored.logout();
      expect(await store.read(), isNull);
      expect(restored.user, isNull);
      auth.dispose();
      restored.dispose();
    },
  );

  test(
    'network failure preserves saved token; confirmed 401 clears it',
    () async {
      final store = MemoryTokenStore();
      await store.write('opaque-test-session');
      final api = FakeAuthApi(role: UserRole.admin)
        ..profileFailure = const ApiFailure('Offline');
      final auth = AuthProvider(api, store);
      await auth.restoreSession();
      expect(auth.status, AuthStatus.restoreError);
      expect(await store.read(), isNotNull);
      expect(auth.user, isNull);
      api.profileFailure = null;
      await auth.recover();
      expect(auth.status, AuthStatus.authenticated);
      api.profileFailure = const ApiFailure('Expired', status: 401);
      await auth.restoreSession();
      expect(auth.status, AuthStatus.signedOut);
      expect(await store.read(), isNull);
      auth.dispose();
    },
  );

  test('pending login cannot restore a session after logout; old 401 cannot clear a new login', () async {
    final api = FakeAuthApi(role: UserRole.admin)
      ..pendingLogin = Completer<AuthResult>();
    final store = MemoryTokenStore();
    final auth = AuthProvider(api, store);
    await auth.restoreSession();
    final pending = auth.login(
      'test@example.invalid',
      'synthetic-test-password',
    );
    expect(auth.status, AuthStatus.signingIn);
    await auth.logout();
    api.pendingLogin!.complete(AuthResult('old-test-session', api.profile));
    expect(await pending, false);
    expect(await store.read(), isNull);
    api.pendingLogin = null;
    await auth.login('test@example.invalid', 'synthetic-test-password');
    final old = auth.generation;
    await auth.logout();
    await auth.login('test@example.invalid', 'synthetic-test-password');
    await auth.expireIfCurrent(old);
    expect(auth.status, AuthStatus.authenticated);
    auth.dispose();
  });

  test(
    'incorrect credentials show safe error and do not persist a token',
    () async {
      final api = FakeAuthApi(role: UserRole.admin)
        ..loginFailure = const ApiFailure(
          'Invalid email or password.',
          status: 401,
        );
      final store = MemoryTokenStore();
      final auth = AuthProvider(api, store);
      await auth.restoreSession();
      expect(
        await auth.login('test@example.invalid', 'synthetic-test-password'),
        false,
      );
      expect(auth.message, 'Invalid email or password.');
      expect(await store.read(), isNull);
      auth.dispose();
    },
  );
}
