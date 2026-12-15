import 'dart:async';

import 'package:assetcare/core/services/health_models.dart';
import 'package:assetcare/core/theme/app_theme.dart';
import 'package:assetcare/features/dashboard/dashboard_provider.dart';
import 'package:assetcare/main.dart';
import 'package:assetcare/screens/welcome_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'helpers/fake_health_api.dart';

void main() {
  testWidgets('shows AssetCare welcome content', (tester) async {
    await tester.pumpWidget(
      AssetCareApp(diagnosticsOnly: true, healthApi: FakeHealthApi()),
    );
    await tester.pumpAndSettle();

    expect(find.text('AssetCare'), findsOneWidget);
    expect(find.text('Asset Inspection & Maintenance'), findsOneWidget);
    expect(find.text('Welcome to better asset care.'), findsOneWidget);
    expect(find.text('Connected'), findsNWidgets(3));
    expect(find.text('Application ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('welcome fits ${size.width} x ${size.height} with large text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => DashboardProvider(FakeHealthApi())..refresh(),
          child: MaterialApp(
            theme: createAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const WelcomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AssetCare'), findsOneWidget);
      await tester.ensureVisible(find.text('Refresh'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows loading until mocked health request finishes', (
    tester,
  ) async {
    final request = Completer<HealthResponse>();
    final api = FakeHealthApi()..pendingHealth = request.future;
    await tester.pumpWidget(
      AssetCareApp(diagnosticsOnly: true, healthApi: api),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    request.complete(
      const HealthResponse(status: 'ok', service: 'AssetCare API'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Connected'), findsNWidgets(3));
  });

  testWidgets('shows actual partial service failure and refreshes', (
    tester,
  ) async {
    final api = FakeHealthApi()
      ..readiness = const ReadinessResponse(
        database: ServiceConnection.connected,
        storage: ServiceConnection.unavailable,
      );
    await tester.pumpWidget(
      AssetCareApp(diagnosticsOnly: true, healthApi: api),
    );
    await tester.pumpAndSettle();
    expect(find.text('Services need attention'), findsOneWidget);
    expect(find.text('Connected'), findsNWidgets(2));
    expect(find.text('Unavailable'), findsOneWidget);
    api.readiness = const ReadinessResponse(
      database: ServiceConnection.connected,
      storage: ServiceConnection.connected,
    );
    await tester.ensureVisible(find.text('Refresh'));
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Application ready'), findsOneWidget);
  });

  testWidgets('network failure is friendly and retry recovers', (tester) async {
    final api = FakeHealthApi()..failHealth = true;
    await tester.pumpWidget(
      AssetCareApp(diagnosticsOnly: true, healthApi: api),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cannot reach AssetCare. Please retry.'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    expect(find.text('Not checked'), findsNWidgets(2));
    api.failHealth = false;
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsNWidgets(3));
    expect(api.calls, 2);
    expect(tester.takeException(), isNull);
  });
}
