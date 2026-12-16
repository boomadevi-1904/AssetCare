import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:assetcare/core/native/native_services.dart';
import 'package:assetcare/core/network/api_gateway.dart';
import 'package:assetcare/features/assets/providers/assets_provider.dart';
import 'package:assetcare/features/assets/models/asset.dart';
import 'package:assetcare/features/preparation/preparation_provider.dart';
import 'package:assetcare/features/preparation/preparation_screen.dart';
import 'package:assetcare/features/scanner/scanner_screen.dart';
import 'package:assetcare/features/technicians/technicians_screen.dart';
import 'package:assetcare/main.dart';

import 'helpers/fake_day2_apis.dart';
import 'day3_test.dart' show FakeCamera, FakeLocation, FakeDraftStorage;
import 'revocation_test.dart' show DeviceApi, fixture;

class ManagementGateway extends ApiGateway {
  ManagementGateway() : super(Dio());
  final actions = <String>[];
  Map<String, dynamic>? created;
  bool activeDevice = true;
  final user = <String, dynamic>{
    'id': 'fixture-tech',
    'name': 'New Technician',
    'phoneNumber': '+15555550123',
    'employeeId': 'TECH-TEST',
    'isActive': true,
    'onboardingStatus': 'PENDING_ACTIVATION',
    'createdAt': 'synthetic-date',
  };
  @override
  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    actions.add('$method $path');
    if (path == '/api/auth/reauthenticate') return {'reauthenticated': true};
    if (path == '/api/technicians' && method == 'POST') {
      created = Map.of(body!);
      return {'technician': user};
    }
    if (path.endsWith('/reset-pin') || path.endsWith('/activation-code')) {
      return {
        'technicianName': user['name'],
        'phoneNumber': user['phoneNumber'],
        'code': 'synthetic-one-time-code',
        'expiresAt': 'synthetic-expiry',
      };
    }
    if (path.endsWith('/revoke')) {
      activeDevice = false;
      return {'revoked': true};
    }
    if (path.endsWith('/devices')) {
      return {
        'devices': [
          {
            'id': 'fixture-device',
            'deviceName': 'Test Android',
            'platform': 'android',
            'isActive': activeDevice,
            'registeredAt': 'synthetic-date',
          },
        ],
      };
    }
    return {'technician': user};
  }
}

class RetryPermission extends PermissionService {
  bool denied = true;
  int requests = 0;
  @override
  Future<void> camera() async {
    requests++;
    if (denied) throw const NativeFailure('Camera permission denied.');
  }
}

class FakeScanner extends MobileScannerController {
  FakeScanner() : super(autoStart: false);
  int starts = 0, stops = 0;
  @override
  Future<void> start({
    CameraFacing? cameraDirection,
    CameraLensType? cameraLensType,
  }) async {
    starts++;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    try {
      await super.dispose();
    } catch (_) {
      /* No native camera platform is installed in this widget test. */
    }
  }
}

class LookupApi extends FakeAssetsApi {
  int lookups = 0;
  bool unknown = false;
  @override
  Future<Asset> byCode(String code) async {
    lookups++;
    if (unknown) {
      throw const ApiFailure(
        'The requested asset is unavailable.',
        status: 404,
      );
    }
    return testAsset;
  }
}

Future<void> tapVisible(WidgetTester tester, String text) async {
  final finder = find.text(text);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> sensitiveAction(WidgetTester tester, String action) async {
  await tapVisible(tester, action);
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'synthetic-admin-password');
  await tester.tap(find.text('Confirm'));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'ADMIN creates technician, issues activation, resets PIN and revokes device with confirmations',
    (tester) async {
      final gateway = ManagementGateway();
      addTearDown(() => gateway.dio.close());
      await tester.pumpWidget(
        MaterialApp(home: TechnicianForm(gateway: gateway)),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'New Technician',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone with country code'),
        '+15555550123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Employee ID (optional)'),
        'TECH-TEST',
      );
      await tapVisible(tester, 'Save Technician');
      expect(find.text('Technician details'), findsOneWidget);
      expect(gateway.created!.containsKey('role'), false);
      expect(gateway.created!['email'], '');
      await sensitiveAction(tester, 'Generate / Regenerate Activation Code');
      expect(find.text('Admin-issued activation code'), findsOneWidget);
      expect(find.textContaining('synthetic-one-time-code'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.textContaining('synthetic-one-time-code'), findsNothing);
      await sensitiveAction(tester, 'Reset PIN');
      expect(
        gateway.actions,
        contains('POST /api/technicians/fixture-tech/reset-pin'),
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      final revoke = find.byTooltip('Revoke Device');
      await tester.scrollUntilVisible(
        revoke,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(revoke);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(gateway.activeDevice, true);
      await tester.tap(revoke);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'synthetic-admin-password',
      );
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(gateway.activeDevice, false);
      expect(find.byTooltip('Revoke Device'), findsNothing);
    },
  );
  testWidgets(
    'registered PIN login and logout preserve device; revoked PIN login forces reactivation',
    (tester) async {
      final api = DeviceApi();
      final current = await fixture(api);
      addTearDown(current.dispose);
      await tester.pumpWidget(
        AssetCareApp(authProvider: current, assetsApi: FakeAssetsApi()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Technician Login'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Six-digit PIN'),
        '049273',
      );
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.text('Technician dashboard'), findsOneWidget);
      await tester.tap(find.text('Profile').first);
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Logout');
      expect(current.registration, isNotNull);
      api.pinFailure = const ApiFailure(
        'Revoked',
        status: 401,
        code: 'DEVICE_REVOKED',
      );
      await tester.tap(find.text('Technician Login'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Six-digit PIN'),
        '049273',
      );
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Device reactivation required'), findsWidgets);
      expect(find.text('Use Biometrics'), findsNothing);
      expect(current.registration, isNull);
    },
  );
  testWidgets(
    'local registration removal warns about server state and requires a new activation code',
    (tester) async {
      final auth = await fixture(DeviceApi());
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Technician Login'));
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Remove local registration');
      expect(
        find.textContaining('does not confirm server revocation'),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove locally'));
      await tester.pumpAndSettle();
      expect(auth.registration, isNull);
      expect(auth.message, contains('not confirmed'));
      expect(find.text('Six-digit PIN'), findsNothing);
      expect(find.text('Verify'), findsOneWidget);
    },
  );
  testWidgets(
    'Profile deregistration requires confirmation and clears authenticated screens',
    (tester) async {
      final auth = await fixture(DeviceApi());
      await auth.technicianLogin('049273');
      addTearDown(auth.dispose);
      await tester.pumpWidget(
        AssetCareApp(authProvider: auth, assetsApi: FakeAssetsApi()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile').first);
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Deregister Device');
      await tester.tap(find.text('Deregister'));
      await tester.pumpAndSettle();
      expect(auth.user, isNull);
      expect(auth.registration, isNull);
      expect(find.text('Technician dashboard'), findsNothing);
    },
  );
  testWidgets(
    'camera denial, retry/cancellation and GPS failure keep preparation safe',
    (tester) async {
      final camera = FakeCamera()..denied = true,
          location = FakeLocation()..fail = true;
      final draft = PreparationProvider(
        'test-user',
        camera: camera,
        location: location,
        storage: FakeDraftStorage(),
        recoverOnStart: false,
      );
      addTearDown(draft.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: draft,
          child: const MaterialApp(home: PreparationScreen()),
        ),
      );
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Camera permission denied'), findsOneWidget);
      camera.denied = false;
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();
      expect(draft.photoPath, isNull);
      expect(find.text('Photo captured: No'), findsOneWidget);
      await tester.tap(find.text('Capture Location'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Location timed out'), findsOneWidget);
      expect(draft.position, isNull);
      location.fail = false;
      await tester.tap(find.text('Capture Location'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Accuracy: 1000.0 m'), findsOneWidget);
    },
  );
  testWidgets(
    'scanner permission retry, malformed QR and unknown asset are handled without duplicate navigation',
    (tester) async {
      final permissions = RetryPermission(),
          controller = FakeScanner(),
          api = LookupApi()..unknown = true;
      final assets = AssetsProvider(api, isAdmin: false),
          draft = PreparationProvider(
            'test-user',
            camera: FakeCamera(),
            storage: FakeDraftStorage(),
            recoverOnStart: false,
          );
      addTearDown(assets.dispose);
      addTearDown(draft.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: assets),
            ChangeNotifierProvider.value(value: draft),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ScannerScreen(
                permissions: permissions,
                controller: controller,
                previewBuilder: (controller, detect) => Column(
                  children: [
                    TextButton(
                      onPressed: () => detect('https://example.invalid'),
                      child: const Text('Detect invalid QR'),
                    ),
                    TextButton(
                      onPressed: () {
                        detect('ASSETCARE:V1:TEST-001');
                        detect('ASSETCARE:V1:TEST-001');
                      },
                      child: const Text('Detect asset'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Start / Retry scanner'));
      await tester.pumpAndSettle();
      expect(permissions.requests, 1);
      expect(controller.starts, 0);
      expect(find.textContaining('Camera unavailable'), findsOneWidget);
      permissions.denied = false;
      await tester.tap(find.text('Start / Retry scanner'));
      await tester.pumpAndSettle();
      expect(controller.starts, 1);
      await tester.tap(find.text('Detect invalid QR'));
      await tester.pumpAndSettle();
      expect(api.lookups, 0);
      expect(find.text('Scan an AssetCare V1 asset QR code.'), findsOneWidget);
      await tester.tap(find.text('Detect asset'));
      await tester.pumpAndSettle();
      expect(api.lookups, 1);
      expect(find.text('The requested asset is unavailable.'), findsOneWidget);
      expect(draft.asset, isNull);
      api.unknown = false;
      await tester.tap(find.text('Detect asset'));
      await tester.pumpAndSettle();
      expect(api.lookups, 2);
      expect(find.text('Inspection preparation'), findsOneWidget);
      expect(draft.asset, testAsset);
    },
  );
}
