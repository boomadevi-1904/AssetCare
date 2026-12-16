import 'dart:async';

import 'package:assetcare/features/assets/widgets/asset_qr.dart';
import 'package:assetcare/core/theme/app_theme.dart';
import 'package:assetcare/features/auth/models/app_user.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/features/assets/providers/assets_provider.dart';
import 'package:assetcare/features/assets/screens/asset_form_screen.dart';
import 'package:assetcare/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'helpers/fake_day2_apis.dart';

void main() {
  testWidgets(
    'valid login shows loading then routes to administrator dashboard',
    (tester) async {
      final api = FakeAuthApi(role: UserRole.admin)
        ..pendingLogin = Completer<AuthResult>();
      final auth = AuthProvider(api, MemoryTokenStore());
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Admin Login'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'test@example.invalid',
      );
      await tester.enterText(
        find.byKey(const Key('login-password')),
        'synthetic-test-password',
      );
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      api.pendingLogin!.complete(
        AuthResult('opaque-test-session', api.profile),
      );
      await tester.pumpAndSettle();
      expect(find.text('Admin dashboard'), findsOneWidget);
      await tester.tap(find.text('Profile').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Login'), findsOneWidget);
    },
  );

  testWidgets('login validates inputs and toggles password visibility', (
    tester,
  ) async {
    final auth = AuthProvider(FakeAuthApi(), MemoryTokenStore());
    addTearDown(auth.dispose);
    await tester.pumpWidget(
      AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin Login'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('login-password')),
              matching: find.byType(TextField),
            ),
          )
          .obscureText,
      true,
    );
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const Key('login-password')),
              matching: find.byType(TextField),
            ),
          )
          .obscureText,
      false,
    );
  });

  for (final role in UserRole.values) {
    testWidgets(
      '${role.name} restores correct dashboard, assets and logout clears protected routes',
      (tester) async {
        final store = MemoryTokenStore();
        await store.write('opaque-test-session');
        final registrations = RegistrationStore();
        if (role == UserRole.technician) {
          await registrations.write({
            'phoneNumber': '+15555550123',
            'deviceId': 'synthetic-device',
            'deviceCredential': 'synthetic-secret',
          });
        }
        final auth = AuthProvider(
          FakeAuthApi(role: role),
          store,
          registrationStore: registrations,
        );
        await auth.restoreSession();
        if (role == UserRole.technician) {
          expect(auth.status, AuthStatus.locked);
          await auth.unlockPin('049273');
        }
        addTearDown(auth.dispose);
        await tester.pumpWidget(
          AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            role == UserRole.admin ? 'Admin dashboard' : 'Technician dashboard',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Add Asset'),
          role == UserRole.admin ? findsOneWidget : findsNothing,
        );
        if (role == UserRole.admin) {
          await tester.tap(find.text('Add Asset'));
          await tester.pumpAndSettle();
          for (final entry in {
            'assetCode': 'TEST-NEW',
            'name': 'New Device',
            'category': 'Equipment',
            'location': 'Test Office',
          }.entries) {
            await tester.enterText(
              find.byKey(Key('asset-${entry.key}')),
              entry.value,
            );
          }
          await tester.ensureVisible(find.text('Save Asset'));
          await tester.tap(find.text('Save Asset'));
          await tester.pumpAndSettle();
          expect(find.text('Admin dashboard'), findsOneWidget);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Assets').first);
        await tester.pumpAndSettle();
        expect(find.text('Device Alpha'), findsOneWidget);
        await tester.tap(find.text('Device Alpha'));
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsOneWidget);
        expect(
          assetQrPayload(
            tester.widget<AssetQr>(find.byType(AssetQr)).assetCode,
          ),
          'ASSETCARE:V1:TEST-001',
        );
        expect(
          find.text('Edit Asset'),
          role == UserRole.admin ? findsOneWidget : findsNothing,
        );
        if (role == UserRole.admin) {
          await tester.ensureVisible(find.text('Larger QR preview'));
          await tester.tap(find.text('Larger QR preview'));
          await tester.pumpAndSettle();
          expect(find.byType(QrImageView), findsNWidgets(2));
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Edit Asset'));
          await tester.tap(find.text('Edit Asset'));
          await tester.pumpAndSettle();
          final codeField = find.descendant(
            of: find.byKey(const Key('asset-assetCode')),
            matching: find.byType(TextField),
          );
          expect(tester.widget<TextField>(codeField).enabled, false);
          await tester.enterText(
            find.byKey(const Key('asset-name')),
            'Updated Alpha',
          );
          await tester.ensureVisible(find.text('Save Asset'));
          await tester.tap(find.text('Save Asset'));
          await tester.pumpAndSettle();
          expect(find.text('Updated Alpha'), findsOneWidget);
          await tester.tap(find.byTooltip('Refresh details'));
          await tester.pumpAndSettle();
          expect(find.text('Updated Alpha'), findsOneWidget);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Deactivate Asset'));
          await tester.tap(find.text('Deactivate Asset'));
          await tester.pumpAndSettle();
          expect(find.text('Deactivate asset?'), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Deactivate Asset'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Deactivate'));
          await tester.pumpAndSettle();
          expect(find.text('Inactive'), findsOneWidget);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Reactivate Asset'));
          await tester.tap(find.text('Reactivate Asset'));
          await tester.pumpAndSettle();
          expect(find.text('Active'), findsOneWidget);
        }
        await auth.logout();
        await auth.login('test@example.invalid', 'synthetic-test-password');
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsNothing);
        expect(
          find.text(
            role == UserRole.admin ? 'Admin dashboard' : 'Technician dashboard',
          ),
          findsOneWidget,
        );
        await auth.logout();
        await tester.pumpAndSettle();
        expect(find.text('Admin Login'), findsOneWidget);
        expect(find.byType(QrImageView), findsNothing);
        expect(await store.read(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Admin Login'), findsOneWidget);
      },
    );
  }

  testWidgets('asset search and administrator form validation', (tester) async {
    final api = FakeAssetsApi();
    final assets = AssetsProvider(api, isAdmin: true);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: assets,
        child: MaterialApp(
          theme: createAppTheme(),
          home: const AssetFormScreen(),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Save Asset'));
    await tester.tap(find.text('Save Asset'));
    await tester.pumpAndSettle();
    expect(find.text('Asset code is required.'), findsOneWidget);
    expect(api.items.length, 1);
    await tester.pumpWidget(const SizedBox());
    assets.dispose();

    final store = MemoryTokenStore();
    await store.write('opaque-test-session');
    final auth = AuthProvider(FakeAuthApi(role: UserRole.admin), store);
    addTearDown(auth.dispose);
    await tester.pumpWidget(AssetCareApp(authProvider: auth, assetsApi: api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assets').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('asset-search')),
      'not-present',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.lastSearch, 'not-present');
    expect(find.text('No assets match your filters.'), findsOneWidget);
  });
}
