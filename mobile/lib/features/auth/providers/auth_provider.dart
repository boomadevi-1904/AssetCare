import 'dart:async';
import 'dart:convert';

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
}

class AuthProvider extends ChangeNotifier {
  AuthProvider(this.api, this.store);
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
    if (_disposed || _restoring || _pendingLogout) return;
    _restoring = true;
    final operation = ++_generation;
    status = AuthStatus.restoring;
    message = null;
    user = null;
    _changed();
    try {
      final stored = await store.read();
      if (_disposed || operation != _generation) return;
      _token = stored;
      if (stored == null) {
        status = AuthStatus.signedOut;
      } else {
        final profile = await api.me();
        if (_disposed || operation != _generation) return;
        user = profile;
        status = AuthStatus.authenticated;
        _scheduleExpiry(operation);
      }
    } catch (error) {
      if (_disposed || operation != _generation) return;
      if (error is ApiFailure && error.status == 401) {
        await logout(reason: 'Your session expired. Please sign in again.');
      } else {
        status = AuthStatus.restoreError;
        message = 'Your saved session could not be checked. Retry when connected, or sign out.';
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

  Future<void> expireIfCurrent(int generation) async {
    if (_disposed || generation != _generation || _token == null) return;
    await logout(reason: 'Your session expired. Please sign in again.');
  }

  Future<void> logout({String? reason}) async {
    if (_disposed) return;
    final operation = ++_generation;
    _expiry?.cancel();
    _token = null;
    user = null;
    _pendingLogout = true;
    status = AuthStatus.signingOut;
    message = reason;
    _changed();
    try {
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

  Future<void> recover() => _pendingLogout ? logout() : restoreSession();
  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    super.dispose();
  }
}
