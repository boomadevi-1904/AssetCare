import 'package:assetcare/core/services/health_api.dart';
import 'package:assetcare/core/services/health_models.dart';

class FakeHealthApi extends HealthApi {
  bool failHealth = false;
  bool failReadiness = false;
  int calls = 0;
  Future<HealthResponse>? pendingHealth;
  ReadinessResponse readiness = const ReadinessResponse(
    database: ServiceConnection.connected,
    storage: ServiceConnection.connected,
  );

  @override
  Future<HealthResponse> fetchHealth() async {
    calls++;
    if (pendingHealth != null) return pendingHealth!;
    if (failHealth) {
      throw const HealthApiException('Cannot reach AssetCare. Please retry.');
    }
    return const HealthResponse(status: 'ok', service: 'AssetCare API');
  }

  @override
  Future<ReadinessResponse> fetchReadiness() async {
    if (failReadiness) {
      throw const HealthApiException('Readiness could not be checked.');
    }
    return readiness;
  }
}
