import 'dart:async';

import 'package:assetcare/core/services/health_models.dart';
import 'package:assetcare/features/dashboard/dashboard_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_health_api.dart';

void main() {
  test('initial and loading states do not claim connectivity; duplicate refresh is ignored', () async {
    final pending = Completer<HealthResponse>();
    final api = FakeHealthApi()..pendingHealth = pending.future;
    final provider = DashboardProvider(api);
    expect(provider.status, DashboardStatus.initial);
    expect(provider.apiConnection, ServiceConnection.unknown);
    final first = provider.refresh();
    await provider.refresh();
    expect(provider.status, DashboardStatus.loading);
    expect(api.calls, 1);
    pending.complete(
      const HealthResponse(status: 'ok', service: 'AssetCare API'),
    );
    await first;
    expect(provider.status, DashboardStatus.success);
    provider.dispose();
  });

  test('failed readiness request preserves observed API status and clears stale dependency values', () async {
    final api = FakeHealthApi();
    final provider = DashboardProvider(api);
    await provider.refresh();
    api.failReadiness = true;
    await provider.refresh();
    expect(provider.status, DashboardStatus.networkError);
    expect(provider.apiConnection, ServiceConnection.connected);
    expect(provider.database, ServiceConnection.unknown);
    expect(provider.storage, ServiceConnection.unknown);
    provider.dispose();
  });

  test('pending request can complete after disposal without notifying disposed listeners', () async {
    final pending = Completer<HealthResponse>();
    final provider = DashboardProvider(
      FakeHealthApi()..pendingHealth = pending.future,
    );
    final request = provider.refresh();
    provider.dispose();
    pending.complete(
      const HealthResponse(status: 'ok', service: 'AssetCare API'),
    );
    await request;
  });
}
