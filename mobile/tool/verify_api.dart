import 'dart:io';

import 'package:assetcare/core/network/api_client.dart';
import 'package:assetcare/core/services/health_api.dart';

Future<void> main() async {
  final api = DioHealthApi(createApiClient());
  try {
    final health = await api.fetchHealth();
    final ready = await api.fetchReadiness();
    if (health.status != 'ok' || !ready.isReady) {
      throw StateError('Dependencies not ready.');
    }
    stdout.writeln(
      'PASS: actual Dart/Dio health service reached the live API; PostgreSQL and MinIO are connected.',
    );
    stdout.writeln(
      'This is a host-side smoke check, not physical-device verification.',
    );
  } catch (_) {
    stderr.writeln(
      'Live Dart/Dio verification failed. Check API and infrastructure status.',
    );
    exitCode = 1;
  } finally {
    api.close();
  }
}
