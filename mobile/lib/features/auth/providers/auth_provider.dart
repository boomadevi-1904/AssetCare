import '../../../core/config/app_mode.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../services/registration_store.dart';
import '../../../core/native/native_services.dart';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_gateway.dart';
import '../models/app_user.dart';
import '../services/auth_api.dart';
import '../services/token_store.dart';

enum AuthStatus {
  restoring,
  signedOut,
  signingIn,
  authenticated,
  restoreError,
  signingOut,
  locked,
}

class AuthProvider extends ChangeNotifier {
  AuthProvider(
    this.api,
    this.store, {
    RegistrationStore? registrationStore,
    this.clearUserData,
  }) : registrations = registrationStore ?? RegistrationStore();
  final RegistrationStore registrations;
  final Future<void> Function(String ownerId)? clearUserData;
  bool needsReactivation = false;
  bool offlineMode = false;
  bool _pendingRemoval = false;
  String? _removalOwner;
  String _removalReason = '';
  Map<String, dynamic>? registration;
  BiometricService biometrics = BiometricService();
  final AuthApi api;
  final TokenStore store;
  AuthStatus status = AuthStatus.restoring;
  AppUser? user;
  String? message;
  String? _token;
  int _generation = 0;
  bool _disposed = false;
  bool _restoring = false;
  bool _pendingLogout = false;
  Timer? _expiry;
  Future<void> _storageQueue = Future.value();

  String? get accessToken => _token;
  int get generation => _generation;
  bool get busy => [
    AuthStatus.restoring,
    AuthStatus.signingIn,
    AuthStatus.signingOut,
  ].contains(status);
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _persist(String? token, {int? generation}) {
    final work = _storageQueue.catchError((Object _) {}).then((_) async {
      if (generation != null && generation != _generation) return;
      if (token == null) {
        await store.clear();
      } else {
        await store.write(token);
      }
    });
    _storageQueue = work;
    return work;
  }

  void _scheduleExpiry(int generation) {
    _expiry?.cancel();
    // Decoding is only an early-expiry UI hint. The backend validates all JWT claims.
    try {
      final payload = jsonDecode(
        utf8.decode(
          base64Url.decode(base64Url.normalize(_token!.split('.')[1])),
        ),
      ) as Map<String, dynamic>;
      final expires = DateTime.fromMillisecondsSinceEpoch(
        (payload['exp'] as int) * 1000,
      );
      final remaining = expires.difference(DateTime.now());
      _expiry = Timer(
        remaining.isNegative ? Duration.zero : remaining,
        () => expireIfCurrent(generation),
      );
    } catch (_) {
      /* Opaque test tokens still rely on backend 401 validation. */
    }
  }

  Future<void> restoreSession() async {
    if (_disposed || _restoring || _pendingLogout || _pendingRemoval) return;
    _restoring = true;
    final operation = ++_generation;
    status = AuthStatus.restoring;
    message = null;
    user = null;
    _changed();
    try {
      registration = await registrations.read();
      final stored = await store.read();
      if (_disposed || operation != _generation) return;
      _token = stored;
      if (stored == null) {
        status = AuthStatus.signedOut;
      } else {
        final profile = await api.me();
        if (_disposed || operation != _generation) return;
        if (!profile.isAdmin &&
            (registration == null ||
                (registration!['userId'] != null &&
                    registration!['userId'] != profile.id) ||
                (profile.deviceId != null &&
                    registration!['deviceId'] != profile.deviceId))) {
          // Removing local registration must never bypass technician locking.
          user = profile;
          await removeLocalRegistration();
          return;
        }
        if (!profile.isAdmin &&
            registration != null &&
            registration!['userId'] != profile.id) {
          final savedRegistration = {...registration!, 'userId': profile.id};
          await _persistRegistration(savedRegistration, operation);
          if (_disposed || operation != _generation) return;
          registration = savedRegistration;
        }
        user = profile;
        status = !profile.isAdmin && registration != null
            ? AuthStatus.locked
            : AuthStatus.authenticated;
        if (status == AuthStatus.locked) user = null;
        _scheduleExpiry(operation);
      }
    } catch (error) {
      if (_disposed || operation != _generation) return;
      if (error is ApiFailure && error.requiresReactivation) {
        await removeLocalRegistration(confirmed: true);
      } else if (error is ApiFailure && error.status == 401) {
        await logout(reason: 'Your session expired. Please sign in again.');
      } else {
        if (_offlineProfile() != null && biometricEnabled) {
          status = AuthStatus.locked;
          message = 'Offline access requires biometrics and expires with the saved session.';
        } else {
          status = AuthStatus.restoreError;
          message = 'Your saved session could not be checked. Retry when connected, or sign out.';
        }
      }
    } finally {
      _restoring = false;
      _changed();
    }
  }

  Future<bool> login(String email, String password) async {
    if (_disposed || status != AuthStatus.signedOut) return false;
    final operation = ++_generation;
    status = AuthStatus.signingIn;
    message = null;
    _changed();
    try {
      final result = await api.login(email, password);
      if (_disposed || operation != _generation) return false;
      await _persist(result.accessToken, generation: operation);
      if (_disposed || operation != _generation) return false;
      _token = result.accessToken;
      user = result.user;
      needsReactivation = false;
      status = AuthStatus.authenticated;
      _scheduleExpiry(operation);
      _changed();
      return true;
    } catch (error) {
      if (_disposed || operation != _generation) return false;
      _token = null;
      user = null;
      status = AuthStatus.signedOut;
      message = error is ApiFailure
          ? error.message
          : 'Could not securely start the session. Please retry.';
      _changed();
      return false;
    }
  }

  Future<void> _persistRegistration(
    Map<String, dynamic> value,
    int generation,
  ) {
    final work = _storageQueue.catchError((Object _) {}).then((_) async {
      if (!_disposed && generation == _generation) {
        await registrations.write(value);
      }
    });
    _storageQueue = work;
    return work;
  }

  Future<void> rejectSession(int generation, {String? code}) async {
    if (_disposed ||
        generation != _generation ||
        _pendingLogout ||
        _pendingRemoval) {
      return;
    }
    if (const {
      'DEVICE_REVOKED',
      'ACCOUNT_DISABLED',
      'REACTIVATION_REQUIRED',
    }.contains(code)) {
      await removeLocalRegistration(confirmed: true);
    } else {
      await expireIfCurrent(generation);
    }
  }

  Future<void> removeLocalRegistration({bool confirmed = false}) async {
    if (_disposed || (_pendingRemoval && status == AuthStatus.signingOut)) {
      return;
    }
    _removalOwner ??= user?.id ?? registration?['userId'] as String?;
    if (!_pendingRemoval) {
      _removalReason = confirmed
          ? (AppMode.demo
                ? 'Local device access changed. Ask ADMIN for a new activation code.'
                : 'Device access was revoked or disabled by the server. Ask ADMIN for a new activation code.')
          : (AppMode.demo
                ? 'Registration removed from this demo app. Ask ADMIN for a new activation code.'
                : 'Registration removed from this app. Server device revocation was not confirmed. Contact ADMIN to revoke it and issue a new activation code.');
    }
    final operation = ++_generation;
    _expiry?.cancel();
    _token = null;
    user = null;
    registration = null;
    needsReactivation = true;
    _pendingRemoval = true;
    _pendingLogout = false;
    status = AuthStatus.signingOut;
    message = _removalReason;
    _changed();
    try {
      final work = _storageQueue.catchError((Object _) {}).then((_) async {
        await registrations.clear();
        await store.clear();
        if (_removalOwner != null) await clearUserData?.call(_removalOwner!);
      });
      _storageQueue = work;
      await work;
      if (_disposed || operation != _generation) return;
      _pendingRemoval = false;
      _removalOwner = null;
      status = AuthStatus.signedOut;
    } catch (_) {
      if (_disposed || operation != _generation) return;
      status = AuthStatus.restoreError;
      message = 'Secure local device cleanup failed. Retry cleanup before reactivation.';
    }
    _changed();
  }

  Future<void> expireIfCurrent(int generation) async {
    if (_disposed ||
        _pendingLogout ||
        generation != _generation ||
        _token == null) {
      return;
    }
    await logout(reason: 'Your session expired. Please sign in again.');
  }

  Future<void> logout({String? reason}) async {
    if (_disposed) return;
    if (_pendingRemoval) {
      await removeLocalRegistration();
      return;
    }
    final operation = ++_generation;
    offlineMode = false;
    _expiry?.cancel();
    final hadSession = _token != null;
    user = null;
    _pendingLogout = true;
    status = AuthStatus.signingOut;
    message = reason;
    _changed();
    try {
      if (hadSession) {
        try {
          await api.logout();
        } catch (error) {
          if (error is ApiFailure && error.requiresReactivation) {
            await removeLocalRegistration(confirmed: true);
            return;
          }
          message = 'Signed out locally. Server revocation was not confirmed; the session expires automatically.';
        }
      }
      _token = null;
      await _persist(null);
      if (_disposed || operation != _generation) return;
      _pendingLogout = false;
      status = AuthStatus.signedOut;
    } catch (_) {
      if (_disposed || operation != _generation) return;
      status = AuthStatus.restoreError;
      message =
          'Secure session removal failed. Retry sign out before continuing.';
    }
    _changed();
  }

  Future<Map<String, dynamic>> verifyActivation(String phone, String code) =>
      api.technician('verify-activation', {'phoneNumber': phone, 'code': code});
  Future<bool> technicianLogin(String pin) async {
    final saved = registration;
    if (saved == null) return false;
    return _technicianSession(
      () => api.technician('pin-login', {
        'phoneNumber': saved['phoneNumber'],
        'deviceId': saved['deviceId'],
        'deviceCredential': saved['deviceCredential'],
        'pin': pin,
      }),
    );
  }

  Future<bool> setPin(
    String phone,
    String grant,
    String pin,
    String confirmation,
  ) async {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    final identifier =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    return _technicianSession(() async {
      final result = await api.technician('set-pin', {
        'onboardingCredential': grant,
        'pin': pin,
        'confirmation': confirmation,
        'deviceIdentifier': identifier,
        'deviceName': 'AssetCare Android',
        'platform': 'android',
      });
      result['_registeredPhone'] = phone;
      return result;
    }, onboarding: true);
  }

  Future<bool> _technicianSession(
    Future<Map<String, dynamic>> Function() action, {
    bool onboarding = false,
  }) async {
    if (_disposed ||
        (status != AuthStatus.signedOut &&
            !(onboarding && status == AuthStatus.locked))) {
      return false;
    }
    final operation = ++_generation;
    status = AuthStatus.signingIn;
    message = null;
    _changed();
    try {
      final payload = await action();
      final result = AuthResult.fromJson(payload);
      if (_disposed || operation != _generation) return false;
      if (payload['_registeredPhone'] != null) {
        final saved = <String, dynamic>{
          'phoneNumber': payload['_registeredPhone'],
          'deviceId': (payload['device'] as Map)['id'],
          'deviceCredential': payload['deviceCredential'],
          'userId': result.user.id,
        };
        await _persistRegistration(saved, operation);
        if (_disposed || operation != _generation) return false;
        registration = saved;
      }
      await _persist(result.accessToken, generation: operation);
      if (_disposed || operation != _generation) return false;
      _token = result.accessToken;
      user = result.user;
      offlineMode = false;
      if (!kIsWeb && registration != null) {
        final saved = {
          ...registration!,
          'offlineProfile': result.user.toJson(),
          'validatedAt': DateTime.now().toUtc().toIso8601String(),
        };
        await _persistRegistration(saved, operation);
        if (_disposed || operation != _generation) return false;
        registration = saved;
      }
      needsReactivation = false;
      status = AuthStatus.authenticated;
      _scheduleExpiry(operation);
      _changed();
      return true;
    } catch (e) {
      if (_disposed || operation != _generation) return false;
      if (e is ApiFailure && e.requiresReactivation) {
        await removeLocalRegistration(confirmed: true);
        return false;
      }
      status = AuthStatus.signedOut;
      message = e is ApiFailure ? e.message : 'Could not securely save device registration. Contact ADMIN before retrying activation.';
      _changed();
      return false;
    }
  }

  Future<bool> deregister() async {
    if (user == null || busy) return false;
    final operation = _generation;
    try {
      await api.deregister();
    } on ApiFailure catch (e) {
      if (_disposed || operation != _generation) return false;
      if (e.requiresReactivation) {
        await removeLocalRegistration(confirmed: true);
        return !_pendingRemoval;
      }
      message = 'Server revocation was not confirmed. Connect and retry deregistration.';
      _changed();
      return false;
    } catch (_) {
      if (_disposed || operation != _generation) return false;
      message = 'Server revocation was not confirmed. Connect and retry deregistration.';
      _changed();
      return false;
    }
    if (_disposed || operation != _generation) return false;
    await removeLocalRegistration(confirmed: true);
    return !_pendingRemoval;
  }

  bool get biometricEnabled => registration?['biometricEnabled'] == true;
  Future<bool> enableBiometrics(bool enabled) async {
    final operation = _generation;
    if (registration == null || user == null || user!.isAdmin) return false;
    if (enabled && !await biometrics.authenticate()) {
      message = 'Biometrics unavailable, cancelled or locked. Use PIN.';
      _changed();
      return false;
    }
    if (_disposed ||
        operation != _generation ||
        user == null ||
        registration == null) {
      return false;
    }
    final saved = {...registration!, 'biometricEnabled': enabled};
    await _persistRegistration(saved, operation);
    if (_disposed || operation != _generation || user == null) return false;
    registration = saved;
    _changed();
    return true;
  }

  void lock() {
    if (user == null || user!.isAdmin || status != AuthStatus.authenticated) {
      return;
    }
    user = null;
    status = AuthStatus.locked;
    _changed();
  }

  Future<bool> unlockBiometrics() async {
    if (status != AuthStatus.locked || !biometricEnabled || _token == null) {
      return false;
    }
    final operation = _generation;
    if (!await biometrics.authenticate()) {
      message = 'Biometric unlock cancelled or unavailable. Use PIN.';
      _changed();
      return false;
    }
    if (_disposed || operation != _generation || status != AuthStatus.locked) {
      return false;
    }
    try {
      final profile = await api.me();
      if (_disposed ||
          operation != _generation ||
          status != AuthStatus.locked) {
        return false;
      }
      if (profile.isAdmin) return false;
      user = profile;
      offlineMode = false;
      status = AuthStatus.authenticated;
      _scheduleExpiry(operation);
      _changed();
      return true;
    } on ApiFailure catch (e) {
      if (_disposed ||
          operation != _generation ||
          status != AuthStatus.locked) {
        return false;
      }
      if (e.requiresReactivation) {
        await removeLocalRegistration(confirmed: true);
      } else if (e.status == 401) {
        await logout(reason: 'Session expired. Enter PIN to sign in.');
      } else {
        final cached = _offlineProfile();
        if (cached != null && (e.status == null || e.status == 503)) {
          user = cached;
          offlineMode = true;
          status = AuthStatus.authenticated;
          _scheduleExpiry(operation);
          _changed();
          return true;
        }
        message =
            'Session could not be validated. Check your connection or use PIN.';
        _changed();
      }
      return false;
    }
  }

  // Only a secure snapshot obtained after server authentication is eligible.
  // Local biometrics gate this existing session; they never issue a server token.
  AppUser? _offlineProfile() {
    if (kIsWeb || _token == null || registration == null) return null;
    try {
      final claims = jsonDecode(
        utf8.decode(
          base64Url.decode(base64Url.normalize(_token!.split('.')[1])),
        ),
      ) as Map<String, dynamic>;
      final validated = DateTime.parse(registration!['validatedAt'] as String);
      final now = DateTime.now();
      if (now.isBefore(validated) ||
          now.difference(validated) > const Duration(hours: 4) ||
          now.millisecondsSinceEpoch >= (claims['exp'] as int) * 1000) {
        return null;
      }
      final profile = AppUser.fromJson(
        Map<String, dynamic>.from(registration!['offlineProfile'] as Map),
      );
      if (profile.isAdmin ||
          profile.id != registration!['userId'] ||
          claims['sub'] != profile.id ||
          claims['did'] != registration!['deviceId']) {
        return null;
      }
      return profile;
    } catch (_) {
      return null;
    }
  }

  Future<bool> unlockPin(String pin) async {
    if (status == AuthStatus.locked) status = AuthStatus.signedOut;
    return technicianLogin(pin);
  }

  Future<void> recover() => _pendingRemoval
      ? removeLocalRegistration()
      : _pendingLogout
      ? logout()
      : restoreSession();
  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    super.dispose();
  }
}
