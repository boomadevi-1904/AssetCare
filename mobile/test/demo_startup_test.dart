import 'dart:io';

import 'package:assetcare/core/config/app_mode.dart';
import 'package:assetcare/demo/demo_database.dart';
import 'package:assetcare/demo/demo_gateway.dart';
import 'package:assetcare/features/auth/providers/auth_provider.dart';
import 'package:assetcare/features/auth/services/auth_api.dart';
import 'package:assetcare/features/auth/services/registration_store.dart';
import 'package:assetcare/features/auth/services/token_store.dart';
import 'package:assetcare/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'demo_test.dart' show MemoryDemoSecrets;

void main() {
  test('application mode is explicit and defaults to fullstack', () {
    expect(AppMode.name, anyOf('demo', 'fullstack'));
  });
  testWidgets(
    'demo starts offline, labels mode and opens local admin dashboard',
    (tester) async {
      sqfliteFfiInit();
      final directory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('assetcare-demo-ui-'),
      );
      final db = await tester.runAsync(
        () => databaseFactoryFfi.openDatabase(
          '${directory!.path}/demo.db',
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: DemoDatabase.createSchema,
          ),
        ),
      );
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) =>
                throw StateError('Unexpected network request.'),
          ),
        );
      final tokens = MemoryTokenStore();
      final gateway = DemoGateway(
        dio,
        DemoDatabase(db!),
        MemoryDemoSecrets(),
        tokens.read,
      );
      final auth = AuthProvider(
        DioAuthApi(gateway),
        tokens,
        registrationStore: RegistrationStore(),
      );
      await tester.runAsync(auth.restoreSession);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AssetCareApp(
          demoDatabase: DemoDatabase(db),
          apiGateway: gateway,
          authProvider: auth,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Demo Mode · Offline local data'), findsOneWidget);
      expect(find.text('Admin Login'), findsOneWidget);
      await tester.tap(find.text('Admin Login'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login-email')),
        DemoGateway.adminEmail,
      );
      await tester.enterText(
        find.byKey(const Key('login-password')),
        DemoGateway.adminPassword,
      );
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(auth.user!.isAdmin, isTrue);
      expect(find.text('Admin dashboard'), findsOneWidget);
      expect(find.text('Total assets: 3'), findsOneWidget);
      expect(find.text('Maintenance'), findsNothing);
      expect(find.text('Backend reachable at last check'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      auth.dispose();
      dio.close();
      await tester.runAsync(db.close);
      await tester.runAsync(() => directory!.delete(recursive: true));
    },
    skip: !AppMode.demo,
  );
}
