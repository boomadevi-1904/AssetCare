import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../core/network/api_gateway.dart';

@pragma('vm:entry-point')
Future<void> assetCareBackgroundMessage(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
}

class PushService extends ChangeNotifier {
  static final instance = PushService();
  static const configured = bool.fromEnvironment(
    'FIREBASE_ENABLED',
    defaultValue: false,
  );
  final pendingOpen = ValueNotifier<String?>(null);
  final local = FlutterLocalNotificationsPlugin();
  bool available = false, enabled = false;
  String status =
      'Firebase is not configured. In-app notifications remain available.';
  int _operation = 0;
  Future<void> _cleanup = Future.value();
  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground, _opened;
  Future<void> initialize() async {
    if (!configured ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await Firebase.initializeApp();
      await FirebaseMessaging.instance.setAutoInitEnabled(false);
      FirebaseMessaging.onBackgroundMessage(assetCareBackgroundMessage);
      await local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
        ),
        onDidReceiveNotificationResponse: (response) =>
            pendingOpen.value = response.payload,
      );
      await local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              'assetcare_updates',
              'AssetCare updates',
              description: 'Generic reminders to open AssetCare',
              importance: Importance.defaultImportance,
            ),
          );
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(
        (m) => pendingOpen.value = m.data['notificationId'],
      );
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) pendingOpen.value = first.data['notificationId'];
      final launch = await local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        pendingOpen.value = launch?.notificationResponse?.payload;
      }
      available = true;
      status = 'Push is available. Enable notifications to request permission.';
    } catch (_) {
      status = 'Firebase unavailable. In-app notifications remain available.';
    }
    notifyListeners();
  }

  Future<void> enable(
    ApiGateway api,
    bool Function() authorized, {
    bool requestPermission = true,
  }) async {
    if (!available || !authorized()) return;
    final operation = ++_operation;
    bool current() => operation == _operation && authorized();
    await _cleanup;
    if (!current()) return;
    try {
      final permission = requestPermission
          ? await FirebaseMessaging.instance.requestPermission()
          : await FirebaseMessaging.instance.getNotificationSettings();
      if (!current()) return;
      if (![
        AuthorizationStatus.authorized,
        AuthorizationStatus.provisional,
      ].contains(permission.authorizationStatus)) {
        status = 'Notification permission denied or not requested. Enable it in Settings.';
        enabled = false;
        notifyListeners();
        return;
      }
      await FirebaseMessaging.instance.setAutoInitEnabled(true);
      if (!current()) return;
      Future<void> register(String value) async {
        if (!current()) return;
        try {
          await api.request(
            '/api/devices/push-token',
            method: 'POST',
            body: {'token': value, 'platform': 'android'},
          );
          if (!current()) return;
          status = 'Push registered. Actual delivery still requires phone verification.';
        } catch (_) {
          if (!current()) return;
          status = 'Push registration pending. Retry when connected.';
        }
        notifyListeners();
      }

      await _refresh?.cancel();
      if (!current()) return;
      _refresh = FirebaseMessaging.instance.onRegistered.listen(
        (value) => unawaited(register(value)),
      );
      enabled = true;
      status = 'Push registration requested. Delivery is not yet verified.';
      await FirebaseMessaging.instance.register();
      if (!current()) return;
      await _foreground?.cancel();
      if (!current()) return;
      _foreground = FirebaseMessaging.onMessage.listen((m) {
        if (current()) {
          unawaited(
            local.show(
              id: m.data['notificationId'].hashCode & 0x7fffffff,
              title: 'AssetCare update',
              body: 'Open AssetCare to view your notifications.',
              notificationDetails: const NotificationDetails(
                android: AndroidNotificationDetails(
                  'assetcare_updates',
                  'AssetCare updates',
                  icon: '@drawable/ic_notification',
                ),
              ),
              payload: m.data['notificationId'],
            ),
          );
        }
      });
    } catch (_) {
      if (!current()) return;
      status =
          'Push could not be enabled. In-app notifications remain available.';
    }
    if (current()) notifyListeners();
  }

  Future<void> endSession() {
    _operation++;
    final refresh = _refresh, foreground = _foreground;
    _refresh = null;
    _foreground = null;
    enabled = false;
    _cleanup = _cleanup.catchError((Object _) {}).then((_) async {
      await refresh?.cancel();
      await foreground?.cancel();
      if (available) {
        try {
          await FirebaseMessaging.instance.unregister();
          await FirebaseMessaging.instance.setAutoInitEnabled(false);
          await local.cancelAll();
        } catch (_) {
          /* Server logout/revocation independently disables delivery. */
        }
      }
    });
    return _cleanup;
  }

  @override
  void dispose() {
    unawaited(_opened?.cancel());
    unawaited(endSession());
    super.dispose();
  }
}
