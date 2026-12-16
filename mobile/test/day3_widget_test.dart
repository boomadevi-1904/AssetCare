import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:assetcare/main.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/core/network/api_gateway.dart';

import 'helpers/fake_day2_apis.dart';

class TechnicianApi extends FakeAuthApi {
  bool expired = false;
  int setups = 0;
  @override
  Future<Map<String, dynamic>> technician(
    String action,
    Map<String, dynamic> body,
  ) async {
    if (action == 'verify-activation') {
      if (expired) throw const ApiFailure('Expired', status: 401);
      return {'onboardingCredential': 'synthetic-onboarding'};
    }
    if (action == 'set-pin') {
      setups++;
      return {
        'accessToken': 'synthetic-session',
        'user': {
          'id': profile.id,
          'name': profile.name,
          'email': null,
          'role': 'TECHNICIAN',
          'phoneNumber': '+15555550123',
        },
        'device': {'id': 'synthetic-device'},
        'deviceCredential': 'synthetic-credential',
      };
    }
    throw const ApiFailure('Synthetic failure');
  }
}

void main() {
  testWidgets(
    'locked technician can consume ADMIN reset grant and replace old biometric registration',
    (tester) async {
      final api = TechnicianApi(),
          tokens = MemoryTokenStore(),
          registration = RegistrationStore();
      await tokens.write('synthetic-session');
      await registration.write({
        'deviceId': 'old-device',
        'deviceCredential': 'synthetic-old-secret',
        'phoneNumber': '+15555550123',
        'biometricEnabled': true,
      });
      final auth = AuthProvider(api, tokens, registrationStore: registration);
      addTearDown(auth.dispose);
      await auth.restoreSession();
      expect(auth.status, AuthStatus.locked);
      await tester.pumpWidget(
        AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Enter activation/reset code'));
      await tester.tap(find.text('Enter activation/reset code'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Phone number with country code'),
        '+15555550123',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Activation code'),
        'synthetic',
      );
      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Six-digit PIN'),
        '049273',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm PIN'),
        '049273',
      );
      await tester.ensureVisible(find.text('Set PIN'));
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(api.setups, 1);
      expect(find.text('Technician dashboard'), findsOneWidget);
      expect(auth.registration?['deviceId'], 'synthetic-device');
      expect(auth.biometricEnabled, false);
    },
  );
  testWidgets(
    'role selection, technician activation and PIN confirmation then dashboard',
    (tester) async {
      final api = TechnicianApi(), store = MemoryTokenStore();
      final auth = AuthProvider(api, store);
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Admin Login'), findsOneWidget);
      expect(find.text('Technician Login'), findsOneWidget);
      await tester.tap(find.text('Technician Login'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not an SMS OTP'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Phone number with country code'),
        '+15555550123',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Activation code'),
        'synthetic',
      );
      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();
      expect(find.text('Set six-digit PIN'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Six-digit PIN'),
        '049273',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm PIN'),
        '123',
      );
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(api.setups, 0);
      expect(
        find.text('Enter six digits and matching confirmation.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm PIN'),
        '049273',
      );
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(api.setups, 1);
      expect(find.text('Technician dashboard'), findsOneWidget);
      expect(auth.registration?['deviceCredential'], 'synthetic-credential');
      expect((await auth.registrations.read())!.containsKey('pin'), false);
    },
  );
  testWidgets('expired admin-issued code keeps technician signed out', (
    tester,
  ) async {
    final api = TechnicianApi()..expired = true;
    final auth = AuthProvider(api, MemoryTokenStore());
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Technician Login'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('invalid, expired or unavailable'),
      findsOneWidget,
    );
    expect(auth.user, isNull);
  });
}
